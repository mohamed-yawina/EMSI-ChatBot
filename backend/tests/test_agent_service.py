import io
import json
import sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock

import pytest
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import main
from app.rag import isolated_retriever
from app.rag.isolated_clip import ClipSearchDeferred
from app.services import agent_service, groq_service, vision_service


CATALOG = {
    "id": "catalog", "source": "Brochure-EMSI.pdf", "page": 9, "score": 0.85,
    "chunk_index": 0, "catalog_evidence": True, "retrieval_origin": "qdrant_scroll",
    "content": (
        "Ingénierie Informatique & Réseaux, Ingénierie des Automatismes & Informatique Industrielle, "
        "Génie Industriel, Génie Électrique & Systèmes Intelligents, "
        "Génie Civil, Bâtiments & Travaux Publics, Génie Financier."
    ),
}


def run_baseline(*args, **kwargs):
    return agent_service.run_agent(*args, use_react=False, use_mcp=False, **kwargs)


def _image_bytes():
    buffer = io.BytesIO()
    Image.new("RGB", (2, 2), "blue").save(buffer, format="PNG")
    return buffer.getvalue()


def test_document_workflow_calls_existing_retriever_and_generator_once(monkeypatch):
    retrieve = Mock(return_value=[CATALOG])
    generate = Mock(return_value=CATALOG["content"] + " (Brochure-EMSI.pdf, page 9)")
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = run_baseline("Quelles sont toutes les filières proposées par l'EMSI ?")
    assert result.status == "ok"
    assert result.route == "documents"
    assert result.tool_calls == result.generation_calls == 1
    assert result.sources[0].page == 9
    assert result.answer == generate.return_value
    assert generate.call_args.args[1][0]["retrieval_origin"] == "qdrant_scroll"
    retrieve.assert_called_once()
    generate.assert_called_once()
    assert not main.rag_lock.locked()


def test_unsupported_admission_question_abstains_without_generation(monkeypatch):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[{
        "source": "Brochure-EMSI.pdf", "page": 8, "score": 0.9,
        "content": "J'ai rejoint l'EMSI par admission directe.",
    }]))
    generate = Mock()
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = run_baseline("Quelles sont les conditions d'admission ?")
    assert result.status == "no_evidence"
    assert result.sources == []
    assert "conditions d'admission" in result.answer
    generate.assert_not_called()


@pytest.mark.parametrize("question", ["", "Sa photo", "Montre-moi une photo", "Décris cette image", "Analyse l'image"])
def test_clarifies_unresolved_or_missing_input_without_tools(monkeypatch, question):
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = run_baseline(question)
    assert result.status == "clarification"
    assert result.tool_calls == 0
    retrieve.assert_not_called()


def test_laboratory_route_preserves_classical_confidence_filter(monkeypatch):
    candidates = [
        {"id": "ambiguous", "source": "Brochure-EMSI.pdf", "page": 7,
         "url": "/images/ambiguous.jpeg", "score": 0.34, "visual_margin": 0.005},
        {"id": "laboratory", "source": "Brochure-EMSI.pdf", "page": 14,
         "url": "/images/laboratory.jpeg", "score": 0.3, "visual_margin": 0.08},
    ]
    monkeypatch.setattr(main, "get_cached_images", Mock(return_value=candidates))
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = run_baseline("Montre-moi une photo des laboratoires.")
    assert result.status == "ok" and result.route == "images"
    assert [image.id for image in result.images] == ["laboratory"]
    assert [source.page for source in result.sources] == [14]
    assert result.tool_calls == 1 and result.generation_calls == 0
    retrieve.assert_not_called()


def test_portrait_acceptance_and_rejection_retain_verified_caption(monkeypatch):
    context = {"source": "Brochure-EMSI.pdf", "page": 5, "score": 0.8,
               "content": "Mohammed El Rhabi, Directeur Général de l'EMSI."}
    portrait = {"id": "portrait", "source": "Brochure-EMSI.pdf", "page": 5,
                "url": "/images/portrait.jpeg", "score": 0.3, "caption_verified": True,
                "caption": "Mohammed El Rhabi — Directeur Général de l’EMSI",
                "caption_provenance": {"method": "manual_pdf_layout_review", "page": 5}}
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[context]))
    monkeypatch.setattr(main, "get_cached_images", Mock(return_value=[portrait]))
    result = run_baseline("Photo du directeur général de l'EMSI")
    assert result.status == "ok"
    assert result.images[0].caption_provenance == portrait["caption_provenance"]
    assert result.sources[0].page == 5
    negative = run_baseline("Photo du directeur adjoint de l'EMSI")
    assert negative.status == "no_evidence"
    assert negative.images == negative.sources == []


def test_vision_then_document_verification_is_sequential_and_scoped(monkeypatch):
    order = []
    image = _image_bytes()

    def observe(question, data, mime_type):
        assert data == image and mime_type == "image/png"
        order.append("vision")
        return "Une surface bleue."

    def retrieve(*args, **kwargs):
        order.append("documents")
        return [CATALOG]

    monkeypatch.setattr(vision_service, "generate_image_answer", observe)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = run_baseline("Décris cette image et vérifie les programmes selon la brochure", authorized_image=image, use_llm=False)
    assert result.status == "ok" and result.route == "vision_documents"
    assert result.tool_calls == 2 and result.generation_calls == 0
    assert order == ["vision", "documents"]
    assert "Observation de l’image : Une surface bleue." in result.answer
    assert "Vérification dans la brochure EMSI" in result.answer
    assert [source.page for source in result.sources] == [9]
    assert result.images == []
    assert run_baseline("Décris cette image").status == "clarification"


def test_tool_budget_stops_before_second_tool(monkeypatch):
    monkeypatch.setattr(vision_service, "generate_image_answer", Mock(return_value="Une surface bleue."))
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = run_baseline("Décris selon la brochure", authorized_image=_image_bytes(),
                                     limits=agent_service.AgentLimits(max_tool_calls=1))
    assert result.status == "partial"
    assert result.tool_calls == 1 and result.generation_calls == 0
    assert result.sources == []
    assert result.errors[0].code == "tool_budget_exhausted"
    retrieve.assert_not_called()


def test_zero_budget_and_deadline_terminate_without_new_calls(monkeypatch):
    retrieve = Mock(return_value=[CATALOG])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = run_baseline("Quelles formations ?", limits=agent_service.AgentLimits(max_tool_calls=0))
    assert result.status == "limit_reached" and result.tool_calls == 0
    retrieve.assert_not_called()
    expired = False

    def tool_call(*args, **kwargs):
        nonlocal expired
        expired = True
        return [CATALOG]

    monkeypatch.setattr(agent_service, "_expired", lambda state: expired)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", tool_call)
    result = run_baseline("Quelles formations ?")
    assert result.status == "limit_reached"
    assert result.sources == [] and result.generation_calls == 0
    assert result.tool_calls == 1
    assert result.errors[0].code == "deadline_exceeded"


def test_image_tool_deferral_terminates_without_retry(monkeypatch):
    search = Mock(side_effect=ClipSearchDeferred("RAM"))
    monkeypatch.setattr(main, "get_cached_images", search)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[]))
    result = run_baseline("Photo des laboratoires")
    assert result.status == "unavailable"
    assert result.tool_calls == 1
    assert result.errors[0].code == "tool_unavailable"
    search.assert_called_once()


@pytest.mark.parametrize("raw", [
    "malformed JSON",
    {"status": "ok", "message": "Unsupported claim", "documents": [CATALOG],
     "sources": [{"source": "Brochure-EMSI.pdf", "page": 99, "score": 0.8}]},
])
def test_invalid_tool_evidence_cannot_reach_generator(monkeypatch, raw):
    tool = SimpleNamespace(name="search_documents", invoke=Mock(return_value=raw))
    monkeypatch.setattr(agent_service, "create_rag_tools", lambda **kwargs: [tool])
    generate = Mock()
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = run_baseline("Quelles formations ?")
    assert result.status == "unavailable"
    assert result.sources == []
    assert result.tool_calls == 1
    assert result.errors[0].code in {"invalid_tool_result", "invalid_evidence"}
    generate.assert_not_called()


def test_extractively_answers_from_evidence_instead_of_arbitrary_tool_message(monkeypatch):
    tool = SimpleNamespace(name="search_documents", invoke=Mock(return_value={
        "status": "ok", "message": "Arbitrary ungrounded claim", "documents": [CATALOG],
        "sources": [{"source": "Brochure-EMSI.pdf", "page": 9, "score": 0.85}],
    }))
    monkeypatch.setattr(agent_service, "create_rag_tools", lambda **kwargs: [tool])
    result = run_baseline("Quelles formations ?", use_llm=False)
    assert result.status == "ok"
    assert "Arbitrary ungrounded claim" not in result.answer
    assert "(Brochure-EMSI.pdf, page 9)" in result.answer


def test_campus_offering_scope_is_not_regenerated(monkeypatch):
    general = {**CATALOG, "content": "Les formations proposées par EMSI : " + CATALOG["content"]}
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[general]))
    generate = Mock()
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = run_baseline("Quelles filières propose le campus de Rabat ?")
    assert result.status == "ok"
    assert "ne permettent pas de confirmer" in result.answer
    assert result.generation_calls == 0
    generate.assert_not_called()


@pytest.mark.parametrize("generated", [
    "Une affirmation (Brochure-EMSI.pdf, page 99)",
    "Une affirmation (Brochure-EMSI.pdf, page 9) et une autre (Brochure-EMSI.pdf, page 99)",
    RuntimeError("private detail"),
])
def test_failed_generation_returns_only_classical_cited_fallback(monkeypatch, generated):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[CATALOG]))
    generate = Mock(side_effect=generated) if isinstance(generated, Exception) else Mock(return_value=generated)
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = run_baseline("Quelles formations ?")
    assert result.status == "partial" and result.generation_calls == 1
    assert [source.page for source in result.sources] == [9]
    assert "page 99" not in result.answer and "private detail" not in result.answer
    assert result.errors[0].code in {"generation_unverified", "generation_failed"}


def _selector(monkeypatch, *choices):
    monkeypatch.setenv("GROQ_MODEL", "openai/gpt-oss-20b")
    monkeypatch.setenv("GROQ_API_KEY", "test-only")
    responses = []
    for name, question in choices:
        response = Mock(is_error=False)
        response.json.return_value = {"choices": [{"message": {"tool_calls": [{
            "function": {"name": name, "arguments": json.dumps({"question": question})}
        }]}}]}
        responses.append(response)
    post = Mock(side_effect=responses)
    monkeypatch.setattr(agent_service.httpx, "post", post)
    return post


def test_react_groq_selection_stops_when_evidence_is_sufficient(monkeypatch):
    question = "Quelles sont toutes les filières proposées par l'EMSI ?"
    post = _selector(monkeypatch, ("search_documents", question))
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[CATALOG]))
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "ok" and result.tool_calls == result.selector_calls == 1
    assert result.sources[0].page == 9
    assert result.actions[0].status == "ok"
    assert post.call_args.kwargs["json"]["tool_choice"] == "required"


def test_corrective_reformulation_recovers_catalog(monkeypatch):
    question = "Quelles sont toutes les filières proposées par l'EMSI ?"
    post = _selector(monkeypatch, ("search_documents", question), ("search_documents", "catalogue des diplômes ingénieur et acronymes"))
    retrieve = Mock(side_effect=[[], [CATALOG]])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "ok" and result.tool_calls == 2
    assert result.actions[1].reformulated and result.sources[0].page == 9
    assert retrieve.call_count == 2
    assert "catalogue des diplômes" in retrieve.call_args.args[0]
    assert "no_evidence" in post.call_args.kwargs["json"]["messages"][1]["content"]


def test_dynamic_multimodal_selection_switches_tools_sequentially(monkeypatch):
    question = "Décris les laboratoires et montre-moi des photos des laboratoires"
    _selector(monkeypatch, ("search_images", question), ("search_documents", question))
    order = []
    def search(*args):
        order.append("images")
        return [{"id": "lab", "page": 14, "source": "Brochure-EMSI.pdf", "url": "/images/lab.jpeg", "score": .3, "visual_margin": .08}]
    def retrieve(*args, **kwargs):
        order.append("documents")
        return [{"source": "Brochure-EMSI.pdf", "page": 14, "content": "Les laboratoires disposent de matériels.", "score": .8}]
    monkeypatch.setattr(main, "get_cached_images", search)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "ok" and result.route == "documents_images"
    assert order == ["images", "documents"] and result.tool_calls == 2
    assert result.images[0].id == "lab" and result.sources[0].page == 14


def test_repeated_equivalent_action_is_not_executed(monkeypatch):
    question = "Quelles sont les conditions d'admission ?"
    _selector(monkeypatch, ("search_documents", question), ("search_documents", question.upper()))
    retrieve = Mock(return_value=[])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "no_evidence" and result.tool_calls == 1
    assert result.errors[-1].code == "duplicate_action"
    assert result.sources == []
    retrieve.assert_called_once()


def test_invalid_provider_tool_is_never_executed_and_fallback_is_bounded(monkeypatch):
    _selector(monkeypatch, ("delete_collection", "unsafe"))
    retrieve = Mock(return_value=[CATALOG])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent("Quelles formations ?", use_llm=False)
    assert result.status == "partial" and result.tool_calls == 1
    assert result.errors[0].code == "selector_failed"
    assert result.actions[0].tool == "search_documents"


def test_react_iteration_budget_exhaustion_refuses_missing_evidence(monkeypatch):
    question = "Quelles sont les conditions d'admission ?"
    post = _selector(monkeypatch, ("search_documents", question))
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[]))
    result = agent_service.run_agent(question, use_llm=False, limits=agent_service.AgentLimits(max_iterations=1))
    assert result.status == "limit_reached" and result.tool_calls == 1
    assert result.errors[-1].code == "iteration_budget_exhausted"
    assert result.sources == [] and "conditions d'admission" in result.answer
    post.assert_called_once()


def test_missing_lab_image_can_switch_to_documentary_complement(monkeypatch):
    question = "Montre-moi une photo des laboratoires."
    _selector(monkeypatch, ("search_images", question), ("search_documents", question))
    monkeypatch.setattr(main, "get_cached_images", Mock(return_value=[]))
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[{
        "source": "Brochure-EMSI.pdf", "page": 14, "score": .8,
        "content": "Les laboratoires sont équipés de matériels de travaux pratiques.",
    }]))
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "partial" and result.images == []
    assert [action.tool for action in result.actions] == ["search_images", "search_documents"]
    assert [source.page for source in result.sources] == [14]
    assert "Documentation complémentaire" in result.answer


def test_correction_cannot_substitute_a_different_portrait_identity(monkeypatch):
    question = "Photo du directeur adjoint de l'EMSI"
    _selector(monkeypatch, ("search_images", question), ("search_images", "Photo du directeur général de l'EMSI"))
    search = Mock(return_value=[])
    monkeypatch.setattr(main, "get_cached_images", search)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[]))
    result = agent_service.run_agent(question, use_llm=False)
    assert result.status == "no_evidence" and result.images == result.sources == []
    assert result.errors[-1].code == "duplicate_action"
    search.assert_called_once()

def test_corrective_selector_cannot_switch_campus(monkeypatch):
    question = "Quels laboratoires au campus de Rabat ?"
    _selector(monkeypatch, ("search_documents", question),
              ("search_documents", "laboratoires au campus de Tanger"))
    retrieve = Mock(return_value=[])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent(question, use_llm=False)
    assert result.tool_calls == 1 and result.status == "no_evidence"
    assert result.errors[-1].code == "duplicate_action"
    retrieve.assert_called_once()
