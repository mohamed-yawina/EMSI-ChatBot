"""Isolated, request-local LangGraph orchestration over classical RAG tools."""

from __future__ import annotations

import logging
import re
import time
from typing import Literal

from langchain_core.tools import StructuredTool
from langgraph.errors import GraphRecursionError
from langgraph.graph import END, START, StateGraph
from langsmith import tracing_context
from pydantic import BaseModel, ConfigDict, Field, ValidationError
from typing_extensions import TypedDict

from app import main
from app.rag.conversation import requested_campus_offerings
from app.rag.image_evidence import image_candidate_decision, page_context
from app.rag.image_intent import image_matches_person_evidence, resolve_image_intent
from app.rag.ranking_policy import is_exhaustive_program_question, is_program_duration_question
from app.rag.tools import (
    DocumentEvidence, ImageEvidence, QuestionInput, SourceReference, ToolResult, create_rag_tools,
)
from app.services import groq_service
from app.services.unavailable_answer import (
    has_explicit_admission_criteria, is_admission_question, is_unavailable_answer, unavailable_answer,
)


logger = logging.getLogger(__name__)
ToolName = Literal["search_documents", "search_images", "analyze_image"]
Route = Literal["documents", "images", "vision", "vision_documents", "clarification"]
AgentStatus = Literal["ok", "partial", "no_evidence", "clarification", "unavailable", "limit_reached"]
RECURSION_LIMIT = 8


class AgentLimits(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    max_tool_calls: int = Field(default=2, ge=0, le=2)
    timeout_seconds: float = Field(default=300, gt=0, le=300, allow_inf_nan=False)


class AgentError(BaseModel):
    code: str
    tool: ToolName | None = None


class AgentResponse(BaseModel):
    status: AgentStatus
    route: Route
    answer: str
    sources: list[SourceReference] = Field(default_factory=list)
    images: list[ImageEvidence] = Field(default_factory=list)
    errors: list[AgentError] = Field(default_factory=list)
    tool_calls: int | None = 0
    generation_calls: int | None = 0


class AgentState(TypedDict):
    query: str
    has_authorized_image: bool
    use_llm: bool
    limits: AgentLimits
    deadline: float
    route: Route
    plan: list[ToolName]
    clarification: str
    tool_results: dict[ToolName, ToolResult]
    evidence: list[DocumentEvidence]
    images: list[ImageEvidence]
    citations: list[SourceReference]
    observation: str | None
    errors: list[AgentError]
    tool_calls: int
    generation_calls: int
    response: AgentResponse


def _expired(state: AgentState) -> bool:
    return time.monotonic() >= state["deadline"]


def _analysis(state: AgentState) -> dict:
    query = state["query"]
    normalized = query.casefold().replace("’", "'")
    if state["has_authorized_image"]:
        if any(marker in normalized for marker in ("brochure", "documents emsi", "document emsi", "selon l'emsi")):
            return {"route": "vision_documents", "plan": ["analyze_image", "search_documents"]}
        return {"route": "vision", "plan": ["analyze_image"]}

    if re.search(
        r"\b(?:cette|ma|mon)\s+(?:image|photo)\b|\b(?:image|photo)\s+jointe\b|"
        r"\b(?:analyse|décris|decris|explique)\s+(?:l'|la\s+|cette\s+)(?:image|photo)\b",
        normalized,
    ):
        return {"route": "clarification", "clarification": "Veuillez joindre l'image à analyser."}
    intent = resolve_image_intent(query)
    if intent.requested:
        ambiguous = re.search(r"\b(?:sa|son|ses)\s+(?:photos?|images?|portraits?)\b", normalized)
        bare_image = re.fullmatch(
            r"(?:(?:montre|affiche|donne)(?:[- ]moi)?\s+)?(?:(?:une?|la|le|des|les)\s+)?"
            r"(?:photos?|images?|portraits?|visuels?)\s*[.!?]*", normalized,
        )
        if bare_image or (ambiguous and not intent.person_target):
            return {"route": "clarification", "clarification": "Quelle personne ou quel sujet souhaitez-vous voir ?"}
        return {"route": "images", "plan": ["search_images"]}
    return {"route": "documents", "plan": ["search_documents"]}


def _execute_tools(state: AgentState, tools: dict[str, StructuredTool]) -> dict:
    results: dict[ToolName, ToolResult] = {}
    errors = list(state["errors"])
    calls = state["tool_calls"]
    for name in state["plan"]:
        if _expired(state):
            errors.append(AgentError(code="deadline_exceeded", tool=name))
            break
        if calls >= state["limits"].max_tool_calls:
            errors.append(AgentError(code="tool_budget_exhausted", tool=name))
            break
        calls += 1
        try:
            raw = tools[name].invoke({"question": state["query"]})
            result = ToolResult.model_validate_json(raw) if isinstance(raw, str) else ToolResult.model_validate(raw)
        except Exception as exc:
            logger.warning("Agent tool %s failed (%s)", name, type(exc).__name__)
            errors.append(AgentError(code="invalid_tool_result", tool=name))
            if _expired(state):
                errors.append(AgentError(code="deadline_exceeded", tool=name))
                break
            continue
        if _expired(state):
            errors.append(AgentError(code="deadline_exceeded", tool=name))
            break
        results[name] = result
        if result.status not in {"ok", "no_evidence"}:
            errors.append(AgentError(code=f"tool_{result.status}", tool=name))
    return {"tool_results": results, "tool_calls": calls, "errors": errors}


def _source_key(reference: SourceReference) -> tuple[str, int]:
    return reference.source.strip().casefold(), reference.page


def _matching_sources(evidence: list, citations: list[SourceReference]) -> bool:
    return (bool(evidence) and all(item.source.strip() for item in evidence)
            and {_source_key(item) for item in evidence} == {_source_key(item) for item in citations})


def _valid_image(image: ImageEvidence, question: str) -> bool:
    if not image.url.startswith("/images/") or ".." in image.url.split("/"):
        return False
    intent = resolve_image_intent(question)
    payload = image.model_dump(exclude_none=True)
    if intent.person_target:
        context = page_context(image.source, image.page, intent.person_target)
        return image_matches_person_evidence(payload, [{
            "source": image.source, "page": image.page, "content": context,
        }], intent.person_target)
    return image_candidate_decision(payload, intent, [])[0]


def _validate_evidence(state: AgentState) -> dict:
    errors = list(state["errors"])
    documents: list[DocumentEvidence] = []
    images: list[ImageEvidence] = []
    citations: list[SourceReference] = []
    observation = None
    for name, result in state["tool_results"].items():
        if result.status != "ok":
            continue
        if name == "search_documents":
            payloads = [document.model_dump() for document in result.documents]
            valid = (
                _matching_sources(result.documents, result.sources)
                and all(document.content.strip() for document in result.documents)
                and (not is_admission_question(state["query"]) or has_explicit_admission_criteria(payloads))
            )
            if valid:
                documents = result.documents
        elif name == "search_images":
            valid = _matching_sources(result.images, result.sources) and all(
                _valid_image(image, state["query"]) for image in result.images
            )
            if valid:
                images = result.images
        else:
            valid = bool(result.observation and result.observation.strip()) and not result.sources
            if valid:
                observation = result.observation
        if valid:
            citations.extend(result.sources)
        else:
            errors.append(AgentError(code="invalid_evidence", tool=name))

    unique = {}
    for citation in citations:
        unique.setdefault(_source_key(citation), citation)
    return {"evidence": documents, "images": images, "citations": list(unique.values()),
            "observation": observation, "errors": errors}


def _document_response(state: AgentState, errors: list[AgentError]) -> tuple[str, list[SourceReference], int]:
    query = state["query"]
    if not state["evidence"]:
        return unavailable_answer(query), [], 0
    sources = state["citations"]
    if requested_campus_offerings(query, ()):
        # Preserve the classical campus-scope guard without regenerating its answer.
        return state["tool_results"]["search_documents"].message, sources, 0
    fallback = "Voici les passages retrouvés dans la brochure EMSI :\n\n" + "\n\n".join(
        f"« {groq_service.truncate_text(groq_service.normalize_passage(document.content), 350)} » "
        f"({document.source}, page {document.page})" for document in state["evidence"]
    )
    if not state["use_llm"]:
        return fallback, sources, 0
    if _expired(state):
        errors.append(AgentError(code="deadline_exceeded"))
        return fallback, sources, 0

    documents = [document.model_dump(exclude_none=True) for document in state["evidence"]]
    try:
        answer = groq_service.generate_answer(query, documents)
        if _expired(state):
            errors.append(AgentError(code="deadline_exceeded"))
            return fallback, sources, 1
        if is_unavailable_answer(answer):
            return unavailable_answer(query), [], 1
        catalog = is_exhaustive_program_question(query) or is_program_duration_question(query)
        _, references = groq_service.build_context_with_references(
            documents, max_documents=8 if catalog else groq_service.MAX_DOCUMENTS,
            max_chars_per_document=1200 if catalog else groq_service.MAX_CHARS_PER_DOCUMENT,
        )
        cited = groq_service.get_cited_documents(answer, references)
        known_citations = {f"({entry['source']}, page {entry['page']})" for entry in references.values()}
        answer_citations = set(re.findall(r"\([^()\n]+,\s*page\s+\d+\)", answer, flags=re.IGNORECASE))
        if (not cited or not answer_citations.issubset(known_citations)
                or groq_service.UNVERIFIED_REFERENCE in answer or "[[REF:" in answer):
            errors.append(AgentError(code="generation_unverified"))
            return fallback, sources, 1
        return answer, [SourceReference.model_validate(document) for document in cited], 1
    except Exception as exc:
        logger.warning("Agent generation failed (%s)", type(exc).__name__)
        errors.append(AgentError(code="generation_failed"))
        return fallback, sources, 1


def _respond(state: AgentState) -> dict:
    route = state["route"]
    errors = list(state["errors"])
    sources = state["citations"]
    generation_calls = 0
    if route == "clarification":
        response = AgentResponse(status="clarification", route=route, answer=state["clarification"])
        return {"response": response}

    if route == "images":
        intent = resolve_image_intent(state["query"])
        if state["images"]:
            answer = main._answer_for_images(intent.mode, [image.model_dump() for image in state["images"]])
        else:
            answer = main._person_photo_not_verified() if intent.person_target else main._no_relevant_image_answer(intent.mode)
    elif route == "documents":
        answer, sources, generation_calls = _document_response(state, errors)
    else:
        answer = (f"Observation de l’image : {state['observation']}" if state["observation"]
                  else "L’analyse de l’image est indisponible.")
        if route == "vision_documents":
            documentary, sources, generation_calls = _document_response(state, errors)
            answer += f"\n\nVérification dans la brochure EMSI : {documentary}"

    has_evidence = bool(sources or state["images"] or state["observation"])
    limited = any(error.code in {"deadline_exceeded", "tool_budget_exhausted"} for error in errors)
    if has_evidence:
        incomplete = route == "vision_documents" and not (state["observation"] and sources)
        status = "partial" if errors or incomplete else "ok"
    elif limited:
        status = "limit_reached"
        answer = "La limite d’exécution a été atteinte. Veuillez réessayer."
    elif errors:
        status = "unavailable"
        answer = "La recherche ou l’analyse est temporairement indisponible. Veuillez réessayer."
    else:
        status = "no_evidence"

    response = AgentResponse(status=status, route=route, answer=answer, sources=sources,
                             images=state["images"], errors=errors, tool_calls=state["tool_calls"],
                             generation_calls=generation_calls)
    return {"response": response, "citations": sources, "errors": errors, "generation_calls": generation_calls}


def _build_graph(tools: dict[str, StructuredTool]):
    graph = StateGraph(AgentState)
    graph.add_node("analysis", _analysis)
    graph.add_node("execute_tools", lambda state: _execute_tools(state, tools))
    graph.add_node("validate_evidence", _validate_evidence)
    graph.add_node("respond", _respond)
    graph.add_edge(START, "analysis")
    graph.add_conditional_edges("analysis", lambda state: "respond" if state["route"] == "clarification" else "execute_tools",
                                {"respond": "respond", "execute_tools": "execute_tools"})
    graph.add_edge("execute_tools", "validate_evidence")
    graph.add_edge("validate_evidence", "respond")
    graph.add_edge("respond", END)
    return graph.compile()


def run_agent(query: str, *, authorized_image: bytes | None = None, use_llm: bool = True,
              limits: AgentLimits | None = None) -> AgentResponse:
    """Run one bounded request. Upload ownership must already be verified by the caller.

    The deadline prevents scheduling further work; in-flight synchronous calls
    retain their existing worker/provider timeouts and are never detached.
    """
    try:
        question = QuestionInput(question=query).question
    except ValidationError:
        return AgentResponse(status="clarification", route="clarification", answer="Veuillez préciser votre question.")
    limits = limits or AgentLimits()
    state = {
        "query": question, "has_authorized_image": authorized_image is not None, "use_llm": use_llm,
        "limits": limits, "deadline": time.monotonic() + limits.timeout_seconds,
        "route": "clarification", "plan": [], "clarification": "", "tool_results": {},
        "evidence": [], "images": [], "citations": [], "observation": None, "errors": [],
        "tool_calls": 0, "generation_calls": 0,
    }
    try:
        with tracing_context(enabled=False):
            tools = {tool.name: tool for tool in create_rag_tools(authorized_image=authorized_image)}
            final = _build_graph(tools).invoke(state, config={"recursion_limit": RECURSION_LIMIT, "max_concurrency": 1})
        return final["response"]
    except GraphRecursionError:
        return AgentResponse(status="limit_reached", route="clarification", answer="La limite d’exécution a été atteinte.",
                             errors=[AgentError(code="recursion_limit")], tool_calls=None, generation_calls=None)
    except Exception as exc:
        logger.warning("Agent workflow failed (%s)", type(exc).__name__)
        return AgentResponse(status="unavailable", route="clarification", answer="Le service est temporairement indisponible.",
                             errors=[AgentError(code="workflow_failed")], tool_calls=None, generation_calls=None)
