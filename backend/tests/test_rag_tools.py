import io
import json
import sys
from pathlib import Path
from unittest.mock import Mock

import pytest
from langchain_core.messages import ToolMessage
from langchain_core.utils.function_calling import convert_to_openai_tool
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import main
from app.rag import isolated_retriever
from app.rag.isolated_clip import ClipSearchDeferred
from app.rag.tools import ToolResult, create_rag_tools
from app.services import vision_service


def tools(**kwargs):
    return {tool.name: tool for tool in create_rag_tools(**kwargs)}


def test_tool_schemas_expose_only_bounded_question():
    for name, tool in tools().items():
        schema = convert_to_openai_tool(tool)["function"]
        assert schema["name"] == name
        parameters = schema["parameters"]
        assert set(parameters["properties"]) == {"question"}
        assert parameters["properties"]["question"]["maxLength"] == 1000
        assert parameters["required"] == ["question"]


@pytest.mark.parametrize("args", [{"question": " "}, {"question": "x" * 1001},
                                  {"question": "describe", "image_path": "private.png"}])
def test_invalid_arguments_are_rejected_without_exposing_values(args):
    output = tools()["analyze_image"].invoke(args)
    assert json.loads(output)["status"] == "invalid_input"


def test_document_tool_returns_cited_passage_and_provenance(monkeypatch):
    document = {"id": "chunk-1", "source": "Brochure-EMSI.pdf", "page": 9,
                "content": "La filière Génie Civil est présentée dans le cursus.",
                "score": 0.8, "chunk_index": 1, "retrieval_origin": "vector_search"}
    retrieve = Mock(return_value=[document])
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    tool = tools()["search_documents"]
    result = ToolResult.model_validate(tool.invoke({"question": "Quel est le cursus Génie Civil ?"}))
    assert result.status == "ok"
    assert result.documents[0].content == document["content"]
    assert result.documents[0].retrieval_origin == "vector_search"
    assert result.sources[0].page == 9
    assert retrieve.call_count == 1
    assert not main.rag_lock.locked()


def test_document_tool_does_not_expose_uncited_admission_candidates(monkeypatch):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[{
        "source": "Brochure-EMSI.pdf", "page": 8, "score": 0.9,
        "content": "J'ai rejoint l'EMSI par admission directe.",
    }]))
    result = tools()["search_documents"].invoke({"question": "Quelles sont les conditions d'admission ?"})
    assert result["status"] == "no_evidence"
    assert result["documents"] == result["sources"] == []


def test_tools_share_the_classical_retrieval_lock():
    assert main.rag_lock.acquire(blocking=False)
    try:
        adapters = tools()
        assert adapters["search_documents"].invoke({"question": "Quels programmes ?"})["status"] == "busy"
        assert adapters["search_images"].invoke({"question": "Photo des laboratoires"})["status"] == "busy"
        assert main.rag_lock.locked()
    finally:
        main.rag_lock.release()


def test_document_error_releases_lock_and_hides_exception(monkeypatch):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(side_effect=RuntimeError("private detail")))
    response = tools()["search_documents"].invoke({"question": "Quels programmes ?"})
    assert response["status"] == "unavailable"
    assert "private detail" not in str(response)
    assert not main.rag_lock.locked()


def test_image_tool_preserves_portrait_caption_and_provenance(monkeypatch):
    provenance = {"method": "manual_pdf_layout_review", "page": 5}
    candidate = {"id": "portrait", "source": "Brochure-EMSI.pdf", "page": 5,
                 "url": "/images/portrait.jpeg", "score": 0.3, "caption_verified": True,
                 "caption": "Mohammed El Rhabi — Directeur Général de l’EMSI",
                 "caption_provenance": provenance}
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[{
        "source": "Brochure-EMSI.pdf", "page": 5, "score": 0.8,
        "content": "Mohammed El Rhabi, directeur général de l’EMSI.",
    }]))
    monkeypatch.setattr(main, "get_cached_images", Mock(return_value=[candidate]))
    tool = tools()["search_images"]
    result = tool.invoke({"question": "Photo du directeur général de l'EMSI"})
    assert result["status"] == "ok"
    assert result["images"][0]["caption_provenance"] == provenance
    assert result["sources"][0]["page"] == 5
    result = tool.invoke({"question": "Photo du directeur adjoint de l'EMSI"})
    assert result["status"] == "no_evidence"
    assert result["images"] == []


def test_image_tool_reports_memory_deferral_without_changing_http_contract(monkeypatch):
    monkeypatch.setattr(main, "get_cached_images", Mock(side_effect=ClipSearchDeferred("RAM")))
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[]))
    question = "Photo des laboratoires"
    response = main.chat(main.ChatRequest(question=question, include_images=True))
    assert set(response.model_dump()) == {"answer", "sources", "images"}
    result = tools()["search_images"].invoke({"question": question})
    assert result["status"] == "unavailable"
    assert result["images"] == []


def test_image_tool_requires_explicit_request():
    assert tools()["search_images"].invoke({"question": "Quels sont les laboratoires ?"})["status"] == "invalid_input"


def test_vision_tool_needs_authorized_valid_bytes_and_returns_observation(monkeypatch):
    provider = Mock(return_value="Une surface bleue.")
    monkeypatch.setattr(vision_service, "generate_image_answer", provider)
    question = {"question": "Que vois-tu ?"}
    assert tools()["analyze_image"].invoke(question)["status"] == "no_evidence"
    assert tools(authorized_image=b"not an image")["analyze_image"].invoke(question)["status"] == "invalid_input"
    provider.assert_not_called()

    buffer = io.BytesIO()
    Image.new("RGB", (2, 2), "blue").save(buffer, format="PNG")
    image = buffer.getvalue()
    tool = tools(authorized_image=image)["analyze_image"]
    call = {"type": "tool_call", "name": tool.name, "id": "call-1", "args": question}
    message = tool.invoke(call)
    assert isinstance(message, ToolMessage)
    result = json.loads(message.content)
    assert result["status"] == "ok"
    assert result["observation"] == "Une surface bleue."
    assert result["sources"] == []
    provider.assert_called_once_with(question["question"], image, "image/png")

    provider.side_effect = vision_service.VisionProviderError("private detail")
    result = tool.invoke(question)
    assert result["status"] == "unavailable"
    assert "private detail" not in str(result)
