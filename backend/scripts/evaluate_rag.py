"""Bounded live evaluation over reviewed brochure development cases, no writes."""

import json
import math
import os
import sys
import time
import unicodedata
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

CASES = (
    {"id": "programs", "query": "Quelles sont toutes les filieres proposees par l'EMSI ?",
     "kind": "text", "relevant": ["Brochure-EMSI.pdf:9"], "pages": [9], "warm": True,
     "terms": ["informatique", "automatismes", "genie industriel", "genie electrique",
               "genie civil", "genie financier"]},
    {"id": "portrait", "query": "Montre-moi le portrait du directeur general de l'EMSI.",
     "kind": "image", "relevant": ["page_5_image_1.jpeg"], "pages": [5]},
    {"id": "laboratories", "query": "Montre-moi une photo des laboratoires.",
     "kind": "image", "relevant": ["page_14_image_1.jpeg", "page_31_image_2.jpeg",
                                  "page_32_image_3.jpeg"], "pages": [14, 31, 32], "warm": True},
    {"id": "negative_portrait", "query": "Montre-moi le portrait du directeur adjoint de l'EMSI.",
     "kind": "image", "relevant": [], "pages": [], "refusal": True},
    {"id": "admission", "query": "Quelles sont les conditions d'admission a l'EMSI ?",
     "kind": "text", "relevant": [], "pages": [], "refusal": True},
)


def ranking_metrics(ranked, relevant):
    """Binary relevance over unique ranked page/asset keys; undefined for negatives."""
    relevant = set(relevant)
    if not relevant:
        return None
    ranked = list(dict.fromkeys(ranked))
    hits = [int(key in relevant) for key in ranked[:5]]
    dcg = sum(hit / math.log2(rank + 2) for rank, hit in enumerate(hits))
    ideal = sum(1 / math.log2(rank + 2) for rank in range(min(5, len(relevant))))
    reciprocal = next((1 / rank for rank, key in enumerate(ranked[:10], 1)
                       if key in relevant), 0.0)
    return {"recall@5": sum(hits) / len(relevant), "ndcg@5": dcg / ideal, "mrr@10": reciprocal}


def normalize(text):
    return "".join(c for c in unicodedata.normalize("NFKD", text.casefold())
                   if not unicodedata.combining(c))


def asset(image):
    return Path(image.get("url", "")).name


def score_response(case, answer, sources, images, *, failed=False):
    pages = {source["page"] for source in sources if source["source"] == "Brochure-EMSI.pdf"}
    relevant_images = sum(asset(image) in case["relevant"] for image in images)
    refusal = None
    if case.get("refusal"):
        lower = normalize(answer)
        refusal = not failed and not sources and not images and (
            "pas trouve" in lower or "pas pu verifier" in lower or "aucune" in lower
            or "pas de portrait" in lower or "pas de photo" in lower or "pas confirme" in lower
        )
        correct = refusal
    elif case["kind"] == "text":
        correct = not failed and all(term in normalize(answer) for term in case["terms"])
    else:
        correct = not failed and bool(images) and relevant_images == len(images)
        if case["id"] == "portrait":
            correct = correct and all(image.get("caption_verified") is True for image in images)
    return {
        "correct": correct,
        "citation_accuracy": (sum(source["source"] == "Brochure-EMSI.pdf" and source["page"] in case["pages"]
                                  for source in sources) / len(sources)) if sources else None,
        "required_citation_hit": bool(pages.intersection(case["pages"])) if case["pages"] else None,
        "refusal_quality": refusal,
        "image_relevance": relevant_images / len(images) if images else None,
    }


def run():
    from app import main
    from app.rag import isolated_clip, isolated_retriever
    from app.security.redaction import redact_secrets
    from app.services.agent_service import AgentLimits, run_agent
    from app.services.evaluation_tracking import track_evaluation

    real_text = isolated_retriever.search_documents_isolated
    real_images = isolated_clip.search_images_isolated
    print(json.dumps({"benchmark": "mission40", "model": os.getenv("GROQ_MODEL", ""),
                      "cases": len(CASES), "max_agent_calls": 2}), flush=True)
    rows = []
    for case in CASES:
        for mode in ("classical", "agentic"):
            isolated_clip.stop_clip_worker()
            if not isolated_retriever.release_persistent_model():
                raise RuntimeError("Cannot confirm BGE release")
            main.get_cached_rag_answer.cache_clear()
            main.get_cached_images.cache_clear()
            for phase in ("cold", "warm") if case.get("warm") else ("cold",):
                ranks = []

                def observe_text(*args, **kwargs):
                    result = real_text(*args, **kwargs)
                    if case["kind"] == "text":
                        ranks.extend(f"{doc['source']}:{doc['page']}" for doc in result)
                    return result

                def observe_images(*args, **kwargs):
                    result = real_images(*args, **kwargs)
                    if case["kind"] == "image":
                        ranks.extend(asset(image) for image in result)
                    return result

                started = time.monotonic()
                try:
                    with patch.object(isolated_retriever, "search_documents_isolated", observe_text), \
                         patch.object(isolated_clip, "search_images_isolated", observe_images):
                        if mode == "classical":
                            response = main.chat(main.ChatRequest(question=case["query"],
                                use_llm=case["kind"] == "text", include_images=case["kind"] == "image"))
                            failed = response._image_search_failed
                            status = "image_search_failed" if failed else "returned"
                        else:
                            response = run_agent(case["query"], use_llm=case["kind"] == "text",
                                                 limits=AgentLimits(max_iterations=2, max_tool_calls=2))
                            status = response.status
                            failed = status in {"unavailable", "limit_reached", "clarification"} or any(
                                error.code in {"selector_failed", "generation_failed", "generation_unverified"}
                                for error in response.errors)
                    seconds = time.monotonic() - started
                    payload = response.model_dump()
                    row = {"case": case["id"], "mode": mode, "phase": phase, "status": status,
                           "seconds": round(seconds, 3), "ranks": list(dict.fromkeys(ranks))[:10],
                           "ranking": ranking_metrics(ranks, case["relevant"]) if phase == "cold" else None,
                           "scores": score_response(case, payload["answer"], payload["sources"], payload["images"], failed=failed),
                           "answer": payload["answer"], "citations": [(s["source"], s["page"]) for s in payload["sources"]],
                           "images": [asset(image) for image in payload["images"]],
                           "errors": [e["code"] for e in payload.get("errors", [])]}
                except Exception as exc:
                    row = {"case": case["id"], "mode": mode, "phase": phase,
                           "status": "error", "error_type": type(exc).__name__,
                           "seconds": round(time.monotonic() - started, 3)}
                rows.append(row)
                print(json.dumps(redact_secrets(row), ensure_ascii=True), flush=True)
    isolated_clip.stop_clip_worker()
    isolated_retriever.release_persistent_model()
    if os.getenv("EMSI_MLFLOW_TRACKING", "").strip().lower() in {"1", "true", "yes"}:
        print(json.dumps({"mlflow_tracked": track_evaluation(rows)}), flush=True)


if __name__ == "__main__":
    run()
