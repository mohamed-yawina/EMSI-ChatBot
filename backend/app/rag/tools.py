"""Request-scoped LangChain adapters for the classical, grounded RAG services."""

from __future__ import annotations

import logging
from typing import Any, Literal

from fastapi import HTTPException
from langchain_core.tools import StructuredTool
from pydantic import BaseModel, ConfigDict, Field

from app import main
from app.rag.conversation import build_retrieval_query, normalize_history
from app.rag.image_intent import resolve_image_intent
from app.services import vision_service
from app.security.redaction import redact_secrets


logger = logging.getLogger(__name__)
ToolStatus = Literal["ok", "no_evidence", "invalid_input", "busy", "unavailable", "rate_limited"]


class QuestionInput(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    question: str = Field(min_length=1, max_length=1000, description="A complete user question.")


class SourceReference(BaseModel):
    source: str = Field(min_length=1)
    page: int = Field(ge=1)
    score: float = Field(allow_inf_nan=False)


class DocumentEvidence(SourceReference):
    content: str = Field(min_length=1)
    id: str | None = None
    chunk_index: int | None = None
    semantic_score: float | None = None
    lexical_score: float | None = None
    catalog_bonus: float | None = None
    duration_catalog_bonus: float | None = None
    retrieval_origin: str | None = None
    catalog_evidence: bool | None = None


class ImageEvidence(SourceReference):
    id: str
    url: str
    filename: str | None = None
    width: int | None = None
    height: int | None = None
    aspect_ratio: float | None = None
    visual_margin: float | None = None
    caption: str | None = None
    caption_verified: bool | None = None
    caption_provenance: dict[str, Any] | None = None


class ToolResult(BaseModel):
    status: ToolStatus
    message: str
    sources: list[SourceReference] = Field(default_factory=list)
    documents: list[DocumentEvidence] = Field(default_factory=list)
    images: list[ImageEvidence] = Field(default_factory=list)
    observation: str | None = None


def _result(status: ToolStatus, message: str, **evidence) -> dict[str, Any]:
    return redact_secrets(ToolResult(status=status, message=message, **evidence).model_dump(mode="json", exclude_none=True))


def _search_documents(question: str, history=()) -> dict:
    if not main.rag_lock.acquire(blocking=False):
        return _result("busy", "Another retrieval is in progress. Retry later.")
    try:
        question = " ".join(question.split())
        answer, sources, documents = main._compute_rag_answer(
            question, False, build_retrieval_query(question, history), history=history,
            return_source_evidence=True,
        )
        return _result(
            "ok" if documents and sources else "no_evidence", answer,
            sources=sources, documents=documents,
        )
    except Exception as exc:
        logger.warning("Document tool failed (%s)", type(exc).__name__)
        return _result("unavailable", "Document retrieval is temporarily unavailable.")
    finally:
        main.rag_lock.release()


def _search_images(question: str, history=()) -> dict:
    if not resolve_image_intent(question, history).requested:
        return _result("invalid_input", "Provide an explicit brochure image request.")
    try:
        response = main.chat(main.ChatRequest(question=question, use_llm=False, include_images=True, history=list(history)))
        if response._image_search_failed:
            status = "unavailable"
        else:
            status = "ok" if response.images else "no_evidence"
        return _result(status, response.answer, sources=response.sources, images=response.images)
    except HTTPException as exc:
        if exc.status_code == 503:
            return _result("busy", "Another retrieval is in progress. Retry later.")
        return _result("unavailable", "Image retrieval is temporarily unavailable.")
    except Exception as exc:
        logger.warning("Image tool failed (%s)", type(exc).__name__)
        return _result("unavailable", "Image retrieval is temporarily unavailable.")


def create_rag_tools(*, authorized_image: bytes | None = None, history=()) -> tuple[StructuredTool, ...]:
    """Create tools for one request; the caller must authorize any supplied upload first.

    Only the question is visible to the model. Image bytes come from the trusted
    caller, and these tools never accept a storage key, path or external URL.
    """
    history = tuple(redact_secrets(normalize_history(history)))

    def search_documents(question: str) -> dict:
        return _search_documents(redact_secrets(question), history)

    def search_images(question: str) -> dict:
        return _search_images(redact_secrets(question), history)

    def analyze_image(question: str) -> dict:
        if authorized_image is None:
            return _result("no_evidence", "No authorized image is attached to this request.")
        try:
            mime_type, _, _, _ = vision_service.validate_image(authorized_image)
            observation = vision_service.generate_image_answer(redact_secrets(question), authorized_image, mime_type)
            return _result("ok", "Visual observation only; documentary claims require document retrieval.",
                           observation=observation)
        except vision_service.VisionInputError:
            return _result("invalid_input", "The attached image is invalid or exceeds upload limits.")
        except vision_service.VisionProviderError as exc:
            if exc.status_code == 429:
                return _result("rate_limited", "Vision provider is rate limited.")
            return _result("unavailable", "Image analysis is temporarily unavailable.")
        except Exception as exc:
            logger.warning("Vision tool failed (%s)", type(exc).__name__)
            return _result("unavailable", "Image analysis is temporarily unavailable.")

    invalid_input = ToolResult(status="invalid_input", message="Supply a nonempty question of at most 1000 characters.").model_dump_json()
    return tuple(
        StructuredTool.from_function(
            func=function, name=name, description=description,
            args_schema=QuestionInput, handle_validation_error=invalid_input,
        )
        for function, name, description in (
            (search_documents, "search_documents", "Retrieve cited EMSI brochure passages. Returns up to eight grounded excerpts; does not generate an answer with an LLM."),
            (search_images, "search_images", "Find up to three grounded brochure images. Supply a complete explicit image request, including a person's name or role for portraits."),
            (analyze_image, "analyze_image", "Describe visible content in the authorized image attached to this request. Returns an observation without documentary citations."),
        )
    )
