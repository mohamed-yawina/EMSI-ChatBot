from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4
from unittest.mock import Mock

import pytest

from app.security.supabase_jwt import SupabaseIdentity
from app.services import approval_service as module
from app.services.conversation_store import ConversationNotFound, SupabaseConversationStore


@pytest.fixture
def context(monkeypatch):
    store = Mock(spec=SupabaseConversationStore)
    monkeypatch.setattr(module, "get_conversation_store", lambda: store)
    user = SupabaseIdentity(str(uuid4()), None)
    args = dict(user=user, conversation_id=uuid4(), request_id=uuid4(),
                action=module.SimulatedAction(description="Preview a sensitive action"))
    return module.ApprovalService(), store, args


def test_pending_approval_and_replay(context):
    service, store, args = context
    pending = service.propose(**args)
    assert pending.status == "pending" and not pending.simulated
    with pytest.raises(module.ApprovalUnavailable):
        service.propose(**args)
    result = service.decide(**args, approval_id=pending.approval_id, decision="approved")
    assert result.status == "approved" and result.simulated
    with pytest.raises(module.ApprovalUnavailable):
        service.decide(**args, approval_id=pending.approval_id, decision="approved")
    store.assert_owned.assert_called_with(args["conversation_id"], args["user"].subject)


@pytest.mark.parametrize("field", ["user", "conversation_id", "request_id", "action"])
def test_exact_binding(context, field):
    service, _, args = context
    pending = service.propose(**args)
    changed = dict(args)
    changed[field] = {
        "user": SupabaseIdentity(str(uuid4()), None),
        "conversation_id": uuid4(), "request_id": uuid4(),
        "action": module.SimulatedAction(description="Different action"),
    }[field]
    with pytest.raises(module.ApprovalUnavailable):
        service.decide(**changed, approval_id=pending.approval_id, decision="approved")
    result = service.decide(**args, approval_id=pending.approval_id, decision="rejected")
    assert result.status == "rejected" and not result.simulated
    with pytest.raises(module.ApprovalUnavailable):
        service.decide(**args, approval_id=pending.approval_id, decision="approved")


def test_expiration_and_owner_check(context, monkeypatch):
    service, store, args = context
    clock = Mock(return_value=100)
    monkeypatch.setattr(module, "monotonic", clock)
    pending = service.propose(**args)
    store.assert_owned.side_effect = ConversationNotFound("Not found")
    with pytest.raises(ConversationNotFound):
        service.decide(**args, approval_id=pending.approval_id, decision="approved")
    store.assert_owned.side_effect = None
    clock.return_value = 401
    result = service.decide(**args, approval_id=pending.approval_id, decision="approved")
    assert result.status == "expired" and not result.simulated


def test_concurrent_resume_only_once(context):
    service, _, args = context
    pending = service.propose(**args)

    def resume():
        try:
            return service.decide(**args, approval_id=pending.approval_id, decision="approved").simulated
        except module.ApprovalUnavailable:
            return False

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert sorted(pool.map(lambda _: resume(), range(2))) == [False, True]


def test_capacity_and_invalid_decision(context):
    _, _, args = context
    service = module.ApprovalService(capacity=1)
    pending = service.propose(**args)
    with pytest.raises(module.ApprovalUnavailable):
        service.propose(**dict(args, request_id=uuid4()))
    with pytest.raises(ValueError):
        service.decide(**args, approval_id=pending.approval_id, decision="pending")
    assert service.decide(**args, approval_id=pending.approval_id, decision="approved").simulated

def test_restart_cannot_resume_previous_approval(context):
    service, _, args = context
    pending = service.propose(**args)
    restarted = module.ApprovalService()
    with pytest.raises(module.ApprovalUnavailable):
        restarted.decide(**args, approval_id=pending.approval_id, decision="approved")


def test_secret_in_approval_description_is_rejected(context, monkeypatch):
    service, _, args = context
    secret = "test-only-sensitive-credential"
    monkeypatch.setenv("GROQ_API_KEY", secret)
    with pytest.raises(ValueError, match="Sensitive data"):
        service.propose(**dict(args, action=module.SimulatedAction(description=secret)))
