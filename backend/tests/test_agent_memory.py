from uuid import uuid4
from unittest.mock import Mock

import pytest

from app.rag import isolated_retriever
from app.security.supabase_jwt import SupabaseIdentity
from app.services import agent_service, groq_service
from app.services.conversation_store import ConversationNotFound, SupabaseConversationStore


def test_memory_owner_order_limits_and_request_exclusion(monkeypatch):
    owner = SupabaseIdentity(str(uuid4()), None)
    conversation, request = uuid4(), uuid4()
    store = Mock(spec=SupabaseConversationStore)
    store.load_recent_messages.return_value = [
        {"role": "user", "content": "current", "sequence_number": 3, "client_request_id": str(request)},
        {"role": "assistant", "content": "abcdef", "sequence_number": 2},
        {"role": "user", "content": "Rabat", "sequence_number": 1},
    ]
    monkeypatch.setattr(agent_service, "get_conversation_store", lambda: store)
    run = Mock()
    monkeypatch.setattr(agent_service, "_run_agent", run)
    agent_service.run_conversation_agent("Et la suite ?", conversation_id=conversation, user=owner,
        request_id=request, memory_limits=agent_service.MemoryLimits(max_messages=2, max_chars=8, max_message_chars=4))
    assert store.mock_calls[0].args == (conversation, owner.subject)
    store.load_recent_messages.assert_called_once_with(conversation, owner.subject, limit=2)
    assert run.call_args.kwargs["history"] == [
        {"role": "user", "content": "abat"}, {"role": "assistant", "content": "cdef"}]
    agent_service.run_agent("Independent")
    assert "history" not in run.call_args.kwargs


def test_memory_denied_before_read(monkeypatch):
    store = Mock(spec=SupabaseConversationStore)
    store.assert_owned.side_effect = ConversationNotFound("Conversation not found.")
    monkeypatch.setattr(agent_service, "get_conversation_store", lambda: store)
    with pytest.raises(ConversationNotFound):
        agent_service.run_conversation_agent("Question", conversation_id=uuid4(),
            user=SupabaseIdentity(str(uuid4()), None))
    store.load_recent_messages.assert_not_called()


@pytest.mark.parametrize("use_mcp", [False, True])
def test_followup_retrieves_context_but_history_is_not_evidence(monkeypatch, use_mcp):
    store = Mock(spec=SupabaseConversationStore)
    store.load_recent_messages.return_value = [
        {"role": "user", "content": "Parlez-moi du campus de Rabat", "sequence_number": 1},
        {"role": "assistant", "content": "Toutes les filieres sont disponibles a Rabat", "sequence_number": 2},
    ]
    monkeypatch.setattr(agent_service, "get_conversation_store", lambda: store)
    retrieve = Mock(return_value=[])
    generate = Mock()
    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    monkeypatch.setattr(groq_service, "generate_answer", generate)
    result = agent_service.run_conversation_agent("Et les filieres ?", conversation_id=uuid4(),
        user=SupabaseIdentity(str(uuid4()), None), use_mcp=use_mcp, use_react=False)
    assert result.status == "no_evidence"
    assert result.sources == []
    assert "rabat" in str(retrieve.call_args).lower()
    generate.assert_not_called()
