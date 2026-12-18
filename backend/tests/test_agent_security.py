from unittest.mock import Mock

import anyio
import pytest

from app import main
from app.rag.tools import create_rag_tools
from app.security.redaction import redact_secrets
from app.services import agent_service, groq_service, mcp_server
from app.services.mcp_client import MCPToolClient


def test_redaction_covers_nested_credentials_and_signed_links(monkeypatch):
    secret = "test-only-sensitive-credential"
    monkeypatch.setenv("GROQ_API_KEY", secret)
    value = {"message": secret, "items": [
        "Bearer abc.def.ghi", "eyJabc.eyJdef.signature",
        "https://example.invalid/storage/sign/private.png?token=private-value",
        "Brochure-EMSI.pdf", 9,
    ]}
    result = redact_secrets(value)
    assert result == {"message": "[redacted]", "items": [
        "Bearer [redacted]", "[redacted token]", "[redacted URL]", "Brochure-EMSI.pdf", 9]}


@pytest.mark.parametrize("use_mcp", [False, True])
def test_bound_history_snapshot_and_secret_redaction(monkeypatch, use_mcp):
    secret = "test-only-sensitive-credential"
    monkeypatch.setenv("SUPABASE_SERVICE_ROLE_KEY", secret)
    history = [{"role": "user", "content": "Campus Rabat"}]
    compute = Mock(return_value=(secret, [{"source": "brochure.pdf", "page": 9, "score": .8}],
                                  [{"source": "brochure.pdf", "page": 9, "score": .8, "content": secret}]))
    monkeypatch.setattr(main, "_compute_rag_answer", compute)
    if use_mcp:
        client = MCPToolClient(mcp_server.create_mcp_server(history=history))
    else:
        tool = create_rag_tools(history=history)[0]
    history[0]["content"] = "Campus Tanger"
    question = "Et les formations ? " + secret
    if use_mcp:
        result = anyio.run(client.invoke, "search_documents", {"question": question}).model_dump()
    else:
        result = tool.invoke({"question": question})
    assert secret not in str(result)
    assert secret not in str(compute.call_args)
    assert compute.call_args.kwargs["history"][0]["content"] == "Campus Rabat"
    assert result["sources"][0]["page"] == 9


def test_generated_response_redacts_secret(monkeypatch):
    secret = "test-only-sensitive-credential"
    monkeypatch.setenv("GROQ_API_KEY", secret)
    monkeypatch.setattr(main, "_compute_rag_answer", Mock(return_value=(
        "Programmes", [{"source": "brochure.pdf", "page": 9, "score": .8}],
        [{"source": "brochure.pdf", "page": 9, "score": .8, "content": "Le programme Genie Civil."}],
    )))
    monkeypatch.setattr(groq_service, "generate_answer", Mock(
        return_value=f"Genie Civil {secret} (brochure.pdf, page 9)"))
    result = agent_service.run_agent("Quel programme ?", use_react=False, use_mcp=False)
    assert result.status == "ok"
    assert secret not in result.answer
    assert "[redacted]" in result.answer
    assert result.sources[0].page == 9
