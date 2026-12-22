"""Privacy-safe structured telemetry. Only fixed labels and numeric summaries leave a request."""

import json
import logging
import math
import os
import time
from contextvars import ContextVar
from datetime import datetime, timedelta, timezone
from functools import wraps
from queue import Queue
from threading import Lock, Thread
from uuid import uuid4

logger = logging.getLogger("emsi.telemetry")
_correlation = ContextVar("rag_correlation", default=None)
_queue = Queue(maxsize=128)
_worker_lock = Lock()
_worker = None

_OPERATIONS = {
    "classical_chat", "conversation_chat", "conversation_vision", "agent_request",
    "conversation_agent", "document_retrieval", "image_retrieval", "groq_text",
    "groq_vision", "groq_selector", "agent_tool",
}
_STATUSES = {
    "ok", "error", "partial", "no_evidence", "clarification", "unavailable",
    "limit_reached", "invalid_input", "busy", "invalid_tool_result", "deadline_exceeded", "rate_limited",
}
_TOOLS = {"search_documents", "search_images", "analyze_image"}
_ROUTES = {"documents", "images", "documents_images", "vision", "vision_documents", "clarification"}
_ERROR_CODES = {
    "deadline_exceeded", "tool_budget_exhausted", "iteration_budget_exhausted",
    "invalid_tool_selection", "selector_failed", "duplicate_action", "invalid_tool_result",
    "tool_invalid_input", "tool_busy", "tool_unavailable", "invalid_evidence",
    "generation_unverified", "generation_failed", "recursion_limit", "workflow_failed", "rate_limited", "tool_rate_limited",
}
_NUMBERS = {"latency_ms", "tool_calls", "iterations", "selector_calls", "generation_calls",
            "documents", "images", "citations", "http_status", "candidates"}


def _enabled(name):
    return os.getenv(name, "").strip().lower() in {"1", "true", "yes"}


def _export_record(record):
    from langsmith import Client
    now = datetime.now(timezone.utc)
    started = now - timedelta(milliseconds=record.get("latency_ms", 0))
    Client(auto_batch_tracing=False, timeout_ms=2000).create_run(
        name=record["operation"], run_type="chain", inputs={},
        outputs=record, start_time=started, end_time=now,
    )


def _export_worker():
    """Send completed, metadata-only runs off the request thread."""
    while True:
        record = _queue.get()
        try:
            _export_record(record)
        except Exception:
            # The exporter is optional; never retry or include exception details.
            pass
        finally:
            _queue.task_done()


def _enqueue(record):
    global _worker
    if not _enabled("EMSI_LANGSMITH_TELEMETRY"):
        return
    with _worker_lock:
        if _worker is None or not _worker.is_alive():
            _worker = Thread(target=_export_worker, daemon=True, name="rag-telemetry")
            _worker.start()
    _queue.put_nowait(record)


def emit(operation, *, event="completed", status="ok", tool=None, route=None, errors=(), **numbers):
    """Drop unrecognized fields, labels and nonnumeric values by construction."""
    try:
        if operation not in _OPERATIONS or event not in {"completed", "rate_limit"}:
            return
        record = {"correlation_id": _correlation.get() or uuid4().hex,
                  "operation": operation, "event": event,
                  "status": status if status in _STATUSES else "error"}
        if tool in _TOOLS:
            record["tool"] = tool
        if route in _ROUTES:
            record["route"] = route
        if errors:
            record["errors"] = [code if code in _ERROR_CODES else "other" for code in errors]
        for name, value in numbers.items():
            if name in _NUMBERS and type(value) in (int, float) and math.isfinite(value) and value >= 0:
                record[name] = value
        logger.info("%s", json.dumps(record, separators=(",", ":")))
        _enqueue(record)
    except Exception:
        # Logging handlers, queue saturation, or exporters cannot fail requests.
        pass


def rate_limit(operation):
    emit(operation, event="rate_limit", status="unavailable", http_status=429)


def _summary(result):
    fields = {}
    for name in ("tool_calls", "iterations", "selector_calls", "generation_calls", "route"):
        value = getattr(result, name, None)
        if value is not None:
            fields[name] = value
    for attr, name in (("sources", "citations"), ("images", "images")):
        value = getattr(result, attr, None)
        if isinstance(value, list):
            fields[name] = len(value)
    if isinstance(result, list):
        fields["candidates"] = len(result)
    fields["errors"] = [getattr(error, "code", "other") for error in getattr(result, "errors", ())]
    fields["status"] = ("partial" if getattr(result, "_image_search_failed", False)
                        else getattr(result, "status", "ok"))
    return fields


def observe(operation):
    """Correlate nested calls without retaining any input, output text or identifiers."""
    def decorate(function):
        @wraps(function)
        def wrapped(*args, **kwargs):
            token = _correlation.set(uuid4().hex) if _correlation.get() is None else None
            started = time.monotonic()
            try:
                result = function(*args, **kwargs)
            except Exception as exc:
                emit(operation, status="error", latency_ms=round((time.monotonic() - started) * 1000, 2),
                     http_status=getattr(exc, "status_code", None))
                raise
            else:
                try:
                    emit(operation, latency_ms=round((time.monotonic() - started) * 1000, 2), **_summary(result))
                except Exception:
                    pass
                return result
            finally:
                if token is not None:
                    _correlation.reset(token)
        return wrapped
    return decorate
