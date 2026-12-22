import io
import sys
import time
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock

import anyio
import pytest
from mcp import Client
from mcp.server import Server
from mcp.types import ListToolsResult, Tool
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import main
from app.rag import isolated_retriever
from app.rag.tools import QuestionInput, ToolResult, create_rag_tools
from app.services import agent_service, mcp_server, vision_service
from app.services.mcp_client import MCPToolClient


DOCUMENT = {"id": "chunk", "source": "Brochure-EMSI.pdf", "page": 9,
            "score": 0.8, "content": "La filière Génie Civil est proposée.",
            "retrieval_origin": "vector_search"}


def test_real_mcp_discovery_and_document_invocation(monkeypatch):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[DOCUMENT]))

    async def check():
        async with Client(mcp_server.create_mcp_server()) as client:
            listing = await client.list_tools()
            assert {tool.name for tool in listing.tools} == set(mcp_server.TOOL_NAMES)
            for tool in listing.tools:
                assert tool.input_schema == QuestionInput.model_json_schema()
                assert tool.output_schema == ToolResult.model_json_schema()
                assert tool.annotations.read_only_hint is True
            result = await client.call_tool("search_documents", {"question": "Quels programmes ?"})
            assert not result.is_error
            evidence = ToolResult.model_validate(result.structured_content)
            assert evidence.status == "ok"
            assert evidence.documents[0].retrieval_origin == "vector_search"
            assert evidence.sources[0].page == 9

    anyio.run(check)


@pytest.mark.parametrize("name,args", [
    ("delete_collection", {"question": "unsafe"}),
    ("search_documents", {"question": " "}),
    ("analyze_image", {"question": "Describe", "path": "private.png"}),
])
def test_server_and_client_reject_invalid_calls(monkeypatch, name, args):
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    server = mcp_server.create_mcp_server()

    async def check():
        adapter = MCPToolClient(server)
        result = await adapter.invoke(name, args)
        assert result.status == "invalid_input"
        async with Client(server) as client:
            raw = await client.call_tool(name, args)
            assert raw.is_error
            assert raw.structured_content["status"] == "invalid_input"

    anyio.run(check)
    retrieve.assert_not_called()


def test_client_preserves_verified_portrait_provenance(monkeypatch):
    portrait = {"id": "portrait", "source": "Brochure-EMSI.pdf", "page": 5, "score": .3,
                "url": "/images/portrait.jpeg", "caption_verified": True,
                "caption": "Mohammed El Rhabi — Directeur Général de l’EMSI",
                "caption_provenance": {"method": "manual_pdf_layout_review", "page": 5}}
    monkeypatch.setattr(main, "get_cached_images", Mock(return_value=[portrait]))
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[{
        "source": "Brochure-EMSI.pdf", "page": 5, "score": .8,
        "content": "Mohammed El Rhabi, directeur général de l'EMSI.",
    }]))
    client = MCPToolClient(mcp_server.create_mcp_server())
    result = anyio.run(client.invoke, "search_images", {"question": "Photo du directeur général"})
    assert result.status == "ok"
    assert result.images[0].caption_provenance == portrait["caption_provenance"]
    assert result.sources[0].page == 5


def test_upload_is_bound_to_one_embedded_server(monkeypatch):
    buffer = io.BytesIO()
    Image.new("RGB", (2, 2), "blue").save(buffer, format="PNG")
    image = buffer.getvalue()
    provider = Mock(return_value="Une surface bleue.")
    monkeypatch.setattr(vision_service, "generate_image_answer", provider)

    async def check():
        authorized = MCPToolClient(mcp_server.create_mcp_server(authorized_image=image))
        anonymous = MCPToolClient(mcp_server.create_mcp_server())
        question = {"question": "Que vois-tu ?"}
        result = await authorized.invoke("analyze_image", question)
        assert result.observation == "Une surface bleue."
        assert result.sources == []
        assert (await anonymous.invoke("analyze_image", question)).status == "no_evidence"

    anyio.run(check)
    provider.assert_called_once_with("Que vois-tu ?", image, "image/png")


def _replace_document_tool(monkeypatch, function):
    tools = [tool for tool in create_rag_tools() if tool.name != "search_documents"]
    tools.append(SimpleNamespace(name="search_documents", description="Read-only search", invoke=function))
    monkeypatch.setattr(mcp_server, "create_rag_tools", lambda **kwargs: tools)


def test_tool_failure_is_sanitized(monkeypatch):
    _replace_document_tool(monkeypatch, Mock(side_effect=RuntimeError("private provider detail")))
    client = MCPToolClient(mcp_server.create_mcp_server())
    result = anyio.run(client.invoke, "search_documents", {"question": "Quels programmes ?"})
    assert result.status == "unavailable"
    assert "private provider detail" not in result.model_dump_json()


def test_timeout_never_detaches_synchronous_retrieval(monkeypatch):
    completed = []

    def slow_call(args):
        time.sleep(.25)
        completed.append(True)
        return ToolResult(status="no_evidence", message="No evidence").model_dump()

    _replace_document_tool(monkeypatch, slow_call)
    client = MCPToolClient(mcp_server.create_mcp_server(), timeout_seconds=.1)
    result = anyio.run(client.invoke, "search_documents", {"question": "Quels programmes ?"})
    assert result.status == "unavailable"
    assert completed == [True]


def test_discovery_fails_closed_for_unexpected_inventory():
    async def list_tools(ctx, params):
        return ListToolsResult(tools=[Tool(name="delete_collection", input_schema={"type": "object"})])

    client = MCPToolClient(Server("unexpected", on_list_tools=list_tools))
    with pytest.raises(RuntimeError, match="MCP tool discovery failed"):
        anyio.run(client.discover)
    with pytest.raises(ValueError, match="embedded MCP server"):
        MCPToolClient("http://localhost:8000/mcp")


def test_agent_uses_real_mcp_adapter_by_default(monkeypatch):
    calls = []
    invoke = MCPToolClient.invoke

    async def record(self, name, arguments):
        calls.append(name)
        return await invoke(self, name, arguments)

    monkeypatch.setattr(MCPToolClient, "invoke", record)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=[DOCUMENT]))
    result = agent_service.run_agent("Quels programmes ?", use_llm=False, use_react=False)
    assert result.status == "ok" and result.sources[0].page == 9
    assert calls == ["search_documents"]
    assert not main.rag_lock.locked()


def test_agent_deadline_covers_mcp_discovery(monkeypatch):
    retrieve = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    result = agent_service.run_agent("Quels programmes ?", limits=agent_service.AgentLimits(timeout_seconds=.000001))
    assert result.status == "limit_reached"
    assert result.errors[0].code == "deadline_exceeded"
    retrieve.assert_not_called()
