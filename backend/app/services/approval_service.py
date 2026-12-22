"""Bounded, process-local approval workflow for an explicitly simulated action."""

from threading import Lock
from datetime import datetime, timedelta, timezone
from time import monotonic
from typing import Literal
from uuid import UUID, uuid4

from langgraph.graph import END, START, StateGraph
from langsmith import tracing_context
from pydantic import BaseModel, ConfigDict, Field
from typing_extensions import TypedDict

from app.security.supabase_jwt import SupabaseIdentity
from app.security.redaction import redact_secrets
from app.services.conversation_store import get_conversation_store

ApprovalStatus = Literal["pending", "approved", "rejected", "expired"]


class SimulatedAction(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    name: Literal["simulate_sensitive_action"] = "simulate_sensitive_action"
    description: str = Field(min_length=1, max_length=500)


class Approval(BaseModel):
    model_config = ConfigDict(frozen=True)
    approval_id: UUID
    conversation_id: UUID
    request_id: UUID
    action: SimulatedAction
    status: ApprovalStatus = "pending"
    simulated: bool = False
    expires_at: datetime


class ApprovalState(TypedDict):
    approval: Approval


class ApprovalUnavailable(LookupError):
    pass


class ApprovalService:
    """Trusted caller supplies a JWT-verified identity; no public endpoint or tool."""

    def __init__(self, *, ttl_seconds: int = 300, capacity: int = 128):
        if not 1 <= ttl_seconds <= 900 or not 1 <= capacity <= 1024:
            raise ValueError("Invalid approval limits.")
        self._ttl = ttl_seconds
        self._capacity = capacity
        self._records: dict[UUID, tuple[str, float, Approval]] = {}
        self._lock = Lock()
        graph = StateGraph(ApprovalState)
        graph.add_node("review", lambda state: state)
        graph.add_node("simulate", self._simulate)
        graph.add_edge(START, "review")
        graph.add_conditional_edges("review", lambda state: state["approval"].status,
                                    {"approved": "simulate", "pending": END,
                                     "rejected": END, "expired": END})
        graph.add_edge("simulate", END)
        self._graph = graph.compile()

    @staticmethod
    def _simulate(state: ApprovalState) -> dict:
        return {"approval": state["approval"].model_copy(update={"simulated": True})}

    @staticmethod
    def _authorize(user: SupabaseIdentity, conversation_id: UUID) -> None:
        if not isinstance(user, SupabaseIdentity) or not user.subject or not isinstance(conversation_id, UUID):
            raise ValueError("Authenticated identity required.")
        get_conversation_store().assert_owned(conversation_id, user.subject)

    def _run(self, approval: Approval) -> Approval:
        with tracing_context(enabled=False):
            return self._graph.invoke({"approval": approval},
                                      config={"recursion_limit": 4, "max_concurrency": 1})["approval"]

    def propose(self, *, user: SupabaseIdentity, conversation_id: UUID,
                request_id: UUID, action: SimulatedAction) -> Approval:
        self._authorize(user, conversation_id)
        if not isinstance(action, SimulatedAction) or not isinstance(request_id, UUID):
            raise ValueError("Invalid simulated action.")
        if redact_secrets(action.description) != action.description:
            raise ValueError("Sensitive data is not permitted in approval descriptions.")
        with self._lock:
            now = monotonic()
            # Expired records can be evicted; their random approval IDs never resume.
            for key, (_, deadline, _) in list(self._records.items()):
                if deadline <= now:
                    del self._records[key]
            for owner, _, previous in self._records.values():
                if (owner, previous.conversation_id, previous.request_id) == (
                        user.subject, conversation_id, request_id):
                    raise ApprovalUnavailable("Request already proposed.")
            if len(self._records) >= self._capacity:
                raise ApprovalUnavailable("Approval capacity reached.")
            approval = self._run(Approval(approval_id=uuid4(), conversation_id=conversation_id,
                                          request_id=request_id, action=action,
                                          expires_at=datetime.now(timezone.utc) + timedelta(seconds=self._ttl)))
            self._records[approval.approval_id] = (user.subject, now + self._ttl, approval)
            return approval

    def decide(self, *, user: SupabaseIdentity, conversation_id: UUID,
               request_id: UUID, approval_id: UUID, action: SimulatedAction,
               decision: Literal["approved", "rejected"]) -> Approval:
        self._authorize(user, conversation_id)
        if decision not in ("approved", "rejected"):
            raise ValueError("Explicit approval or rejection required.")
        with self._lock:
            record = self._records.get(approval_id)
            if record is None:
                raise ApprovalUnavailable("Approval unavailable.")
            owner, deadline, approval = record
            if (owner != user.subject or approval.conversation_id != conversation_id
                    or approval.request_id != request_id or approval.action != action
                    or approval.status != "pending"):
                raise ApprovalUnavailable("Approval unavailable.")
            status = "expired" if monotonic() >= deadline else decision
            # Consume before executing, even if the graph fails.
            consumed = approval.model_copy(update={"status": status})
            self._records[approval_id] = (owner, deadline, consumed)
            result = self._run(consumed)
            self._records[approval_id] = (owner, deadline, result)
            return result


approval_service = ApprovalService()
