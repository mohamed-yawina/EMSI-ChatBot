import io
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


def _image_bytes():
    buffer = io.BytesIO()
    Image.new("RGB", (2, 2), "blue").save(buffer, format="PNG")
    return buffer.getvalue()


def test_document_workflow_calls_existing_retriever_and_generator_once(monkeypatch):
    retrieve = Mock(return_value=[CATALOG])
    generate = Mock(return_value=CATALOG["content"] + " (Brochure-EMSI.pdf, page 9)")
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = agent_service.run_agent("Quelles sont toutes les filières proposées par l'EMSI ?")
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
    result = agent_service.run_agent("Quelles sont les conditions d'admission ?")
    assert result.status == "no_evidence"
    assert result.sources == []
    assert "conditions d'admission" in result.answer
    generate.assert_not_called()


@pytest.mark.parametrize("question", ["", "Sa photo", "Montre-moi une photo", "Décris cette image", "Analyse l'image"])
def test_clarifies_unresolved_or_missing_input_without_tools(monkeypatch, question):
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent(question)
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
    result = agent_service.run_agent("Montre-moi une photo des laboratoires.")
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
    result = agent_service.run_agent("Photo du directeur général de l'EMSI")
    assert result.status == "ok"
    assert result.images[0].caption_provenance == portrait["caption_provenance"]
    assert result.sources[0].page == 5
    negative = agent_service.run_agent("Photo du directeur adjoint de l'EMSI")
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
    result = agent_service.run_agent("Décris cette image et vérifie les programmes selon la brochure", authorized_image=image, use_llm=False)
    assert result.status == "ok" and result.route == "vision_documents"
    assert result.tool_calls == 2 and result.generation_calls == 0
    assert order == ["vision", "documents"]
    assert "Observation de l’image : Une surface bleue." in result.answer
    assert "Vérification dans la brochure EMSI" in result.answer
    assert [source.page for source in result.sources] == [9]
    assert result.images == []
    assert agent_service.run_agent("Décris cette image").status == "clarification"


def test_tool_budget_stops_before_second_tool(monkeypatch):
    monkeypatch.setattr(vision_service, "generate_image_answer", Mock(return_value="Une surface bleue."))
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent("Décris selon la brochure", authorized_image=_image_bytes(),
                                     limits=agent_service.AgentLimits(max_tool_calls=1))
    assert result.status == "partial"
    assert result.tool_calls == 1 and result.generation_calls == 0
    assert result.sources == []
    assert result.errors[0].code == "tool_budget_exhausted"
    retrieve.assert_not_called()


def test_zero_budget_and_deadline_terminate_without_new_calls(monkeypatch):
    retrieve = Mock(return_value=[CATALOG])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent("Quelles formations ?", limits=agent_service.AgentLimits(max_tool_calls=0))
    assert result.status == "limit_reached" and result.tool_calls == 0
    retrieve.assert_not_called()
    expired = False

    def tool_call(*args, **kwargs):
        nonlocal expired
        expired = True
        return [CATALOG]

    monkeypatch.setattr(agent_service, "_expired", lambda state: expired)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", tool_call)
    result = agent_service.run_agent("Quelles formations ?")
    assert result.status == "limit_reached"
    assert result.sources == [] and result.generation_calls == 0
    assert result.tool_calls == 1
    assert result.errors[0].code == "deadline_exceeded"


def test_image_tool_deferral_terminates_without_retry(monkeypatch):
    search = Mock(side_effect=ClipSearchDeferred("RAM"))
    monkeypatch.setattr(main, "get_cached_images", search)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[]))
    result = agent_service.run_agent("Photo des laboratoires")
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
    result = agent_service.run_agent("Quelles formations ?")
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
    result = agent_service.run_agent("Quelles formations ?", use_llm=False)
    assert result.status == "ok"
    assert "Arbitrary ungrounded claim" not in result.answer
    assert "(Brochure-EMSI.pdf, page 9)" in result.answer


def test_campus_offering_scope_is_not_regenerated(monkeypatch):
    general = {**CATALOG, "content": "Les formations proposées par EMSI : " + CATALOG["content"]}
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[general]))
    generate = Mock()
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = agent_service.run_agent("Quelles filières propose le campus de Rabat ?")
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
    result = agent_service.run_agent("Quelles formations ?")
    assert result.status == "partial" and result.generation_calls == 1
    assert [source.page for source in result.sources] == [9]
    assert "page 99" not in result.answer and "private detail" not in result.answer
    assert result.errors[0].code in {"generation_unverified", "generation_failed"}
