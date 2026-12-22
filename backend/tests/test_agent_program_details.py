import json
from pathlib import Path
from unittest.mock import Mock
from uuid import uuid4

import pytest

from app import main
from app.rag import isolated_retriever
from app.rag.program_evidence import structured_program_list_answer
from app.security.supabase_jwt import SupabaseIdentity
from app.services import agent_service, groq_service
from app.services.conversation_store import SupabaseConversationStore


@pytest.fixture
def catalog():
    path = Path(__file__).resolve().parents[2] / "data/processed/Brochure-EMSI/chunks.json"
    chunks = json.loads(path.read_text(encoding="utf-8-sig"))
    return [dict(chunk, score=.9, catalog_evidence=False) for chunk in chunks if chunk["page"] == 9]


@pytest.mark.parametrize("case", ["explicit", "ordinal", "cycle"])
def test_authenticated_catalog_details(monkeypatch, catalog, case):
    _, refs = groq_service.build_context_with_references(catalog)
    listed = groq_service.resolve_answer_references(structured_program_list_answer(catalog, refs), refs)
    turns = [
        {"role": "user", "content": "Quelles sont toutes les filieres proposees par EMSI ?", "sequence_number": 1},
        {"role": "assistant", "content": listed, "sequence_number": 2},
    ]
    if case == "cycle":
        turns.extend([{"role": "user", "content": "La cinquieme filiere ?", "sequence_number": 3},
                      {"role": "assistant", "content": "La filiere demandee est Genie Civil, Batiments & Travaux Publics.", "sequence_number": 4}])
    question = {"explicit": "Quelle est la duree de la formation en Genie Civil ?",
                "ordinal": "Quelle est la cinquieme filiere ?",
                "cycle": "Et son cycle ingenieur ?"}[case]
    store = Mock(spec=SupabaseConversationStore)
    store.load_recent_messages.return_value = turns if case != "explicit" else []
    monkeypatch.setattr(agent_service, "get_conversation_store", lambda: store)
    retrieve = Mock(return_value=catalog)
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    monkeypatch.setattr(agent_service, "_groq_action", lambda state, tools:
                        agent_service.ToolAction(tool="search_documents", question=state["query"]))
    generate = Mock()
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = agent_service.run_conversation_agent(question, conversation_id=uuid4(),
        user=SupabaseIdentity(str(uuid4()), None), use_mcp=True)
    assert result.status == "ok"
    assert result.sources[0].page == 9
    assert "Génie Civil" in result.answer
    if case == "explicit":
        assert "5 années au total" in result.answer
    if case == "cycle":
        assert "3 années" in result.answer and "5 années" not in result.answer
    assert result.tool_calls == 1
    assert "Liste de toutes les filières" in retrieve.call_args.args[0]
    generate.assert_not_called()
    store.assert_owned.assert_called_once()


def test_ordinal_without_history_refuses(monkeypatch, catalog):
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", Mock(return_value=catalog))
    result = agent_service.run_agent("Quelle est la cinquieme filiere ?", use_react=False, use_mcp=False)
    assert result.status == "no_evidence" and not result.sources
