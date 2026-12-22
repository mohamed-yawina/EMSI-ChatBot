"""Request-local MCP server backed by the existing read-only RAG tools."""

from __future__ import annotations

import logging
from threading import Lock

import anyio
from langsmith import tracing_context
from mcp.server import Server
from mcp.types import CallToolResult, ListToolsResult, TextContent, Tool, ToolAnnotations
from pydantic import ValidationError

from app.rag.tools import QuestionInput, ToolResult, create_rag_tools


logger = logging.getLogger(__name__)
TOOL_NAMES = ("search_documents", "search_images", "analyze_image")


def _mcp_result(result: ToolResult) -> CallToolResult:
    return CallToolResult(
        content=[TextContent(type="text", text=result.model_dump_json(exclude_none=True))],
        structured_content=result.model_dump(mode="json", exclude_none=True),
        is_error=result.status not in {"ok", "no_evidence"},
    )


def create_mcp_server(*, authorized_image: bytes | None = None, history=()) -> Server:
    """Construct an embedded server. The caller must authorize an upload first."""
    tools = {tool.name: tool for tool in create_rag_tools(authorized_image=authorized_image, history=history)
             if tool.name in TOOL_NAMES}
    if set(tools) != set(TOOL_NAMES):
        raise RuntimeError("Incomplete RAG tool inventory.")
    call_lock = Lock()

    async def list_tools(ctx, params) -> ListToolsResult:
        return ListToolsResult(tools=[Tool(
            name=name, description=tools[name].description,
            input_schema=QuestionInput.model_json_schema(),
            output_schema=ToolResult.model_json_schema(),
            annotations=ToolAnnotations(read_only_hint=True, destructive_hint=False),
        ) for name in TOOL_NAMES])

    def invoke(name: str, question: QuestionInput) -> ToolResult:
        if not call_lock.acquire(blocking=False):
            return ToolResult(status="busy", message="Another MCP tool call is in progress.")
        try:
            with tracing_context(enabled=False):
                raw = tools[name].invoke(question.model_dump())
            return ToolResult.model_validate_json(raw) if isinstance(raw, str) else ToolResult.model_validate(raw)
        except Exception as exc:
            logger.warning("MCP tool %s failed (%s)", name, type(exc).__name__)
            return ToolResult(status="unavailable", message="The requested tool is temporarily unavailable.")
        finally:
            call_lock.release()

    async def call_tool(ctx, params) -> CallToolResult:
        if params.name not in tools:
            return _mcp_result(ToolResult(status="invalid_input", message="Tool is not allowlisted."))
        try:
            question = QuestionInput.model_validate(params.arguments or {})
        except ValidationError:
            return _mcp_result(ToolResult(status="invalid_input", message="Supply a valid bounded question."))
        # Keep the SDK event loop responsive while waiting for the synchronous
        # RAG worker. Cancellation must never detach a running heavy operation.
        result = await anyio.to_thread.run_sync(invoke, params.name, question, abandon_on_cancel=False)
        return _mcp_result(result)

    return Server("emsi-rag", on_list_tools=list_tools, on_call_tool=call_tool)
