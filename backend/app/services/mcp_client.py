"""Embedded MCP client and LangChain adapter for the synchronous agent."""

from __future__ import annotations

import logging
import math
import time
from functools import partial

import anyio
from langchain_core.tools import StructuredTool
from mcp import Client
from mcp.server import Server
from mcp.types import Tool
from pydantic import ValidationError

from app.rag.tools import QuestionInput, ToolResult
from app.services.mcp_server import TOOL_NAMES, create_mcp_server


logger = logging.getLogger(__name__)


class MCPToolClient:
    """One trusted, embedded server. No model-controlled URL or transport."""

    def __init__(self, server: Server, *, timeout_seconds: float = 300, deadline: float | None = None):
        if not isinstance(server, Server):
            raise ValueError("An embedded MCP server is required.")
        if not math.isfinite(timeout_seconds) or not 0 < timeout_seconds <= 300:
            raise ValueError("MCP timeout must be between 0 and 300 seconds.")
        self._server = server
        self._timeout = timeout_seconds
        self._deadline = deadline

    def _remaining(self, limit: float) -> float:
        if self._deadline is not None:
            limit = min(limit, self._deadline - time.monotonic())
        if limit <= 0:
            raise TimeoutError("MCP deadline elapsed.")
        return limit

    async def discover(self) -> list[Tool]:
        """Discover and validate the entire fixed read-only inventory."""
        try:
            with anyio.fail_after(self._remaining(min(5, self._timeout))):
                async with Client(self._server) as client:
                    listing = await client.list_tools()
            names = [tool.name for tool in listing.tools]
            if len(names) != len(TOOL_NAMES) or set(names) != set(TOOL_NAMES) or listing.next_cursor:
                raise ValueError("Unexpected MCP inventory.")
            for tool in listing.tools:
                if (tool.input_schema != QuestionInput.model_json_schema()
                        or tool.output_schema != ToolResult.model_json_schema()
                        or tool.annotations is None or tool.annotations.read_only_hint is not True
                        or tool.annotations.destructive_hint is not False):
                    raise ValueError("Unexpected MCP tool schema.")
            return listing.tools
        except Exception as exc:
            logger.warning("MCP discovery failed (%s)", type(exc).__name__)
            raise RuntimeError("MCP tool discovery failed.") from None

    async def invoke(self, name: str, arguments: dict) -> ToolResult:
        if name not in TOOL_NAMES:
            return ToolResult(status="invalid_input", message="Tool is not allowlisted.")
        try:
            question = QuestionInput.model_validate(arguments)
        except ValidationError:
            return ToolResult(status="invalid_input", message="Supply a valid bounded question.")
        try:
            timeout = self._remaining(self._timeout)
            started = time.monotonic()
            with anyio.fail_after(timeout):
                async with Client(self._server) as client:
                    raw = await client.call_tool(name, question.model_dump())
            if time.monotonic() - started >= timeout:
                raise TimeoutError("MCP call timed out.")
            result = ToolResult.model_validate(raw.structured_content)
            if raw.is_error != (result.status not in {"ok", "no_evidence"}):
                raise ValueError("Inconsistent MCP result status.")
            return result
        except TimeoutError:
            return ToolResult(status="unavailable", message="The MCP tool timed out.")
        except Exception as exc:
            logger.warning("MCP invocation failed (%s)", type(exc).__name__)
            return ToolResult(status="unavailable", message="The MCP tool is temporarily unavailable.")

    def _invoke_sync(self, name: str, question: str) -> dict:
        result = anyio.run(self.invoke, name, {"question": question})
        return result.model_dump(mode="json", exclude_none=True)

    def as_langchain_tools(self) -> tuple[StructuredTool, ...]:
        invalid = ToolResult(status="invalid_input", message="Supply a valid bounded question.").model_dump_json()
        return tuple(StructuredTool.from_function(
            func=partial(self._invoke_sync, tool.name), name=tool.name,
            description=tool.description or "Read-only RAG tool.", args_schema=QuestionInput,
            handle_validation_error=invalid,
        ) for tool in anyio.run(self.discover))


def create_mcp_tools(*, authorized_image: bytes | None = None, deadline: float | None = None, history=()) -> tuple[StructuredTool, ...]:
    return MCPToolClient(create_mcp_server(authorized_image=authorized_image, history=history), deadline=deadline).as_langchain_tools()
