import json
import logging
import sys
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

from app import main
from app.rag import isolated_retriever
from app.services import agent_service, groq_service, observability, evaluation_tracking


def records(caplog):
    return [json.loads(record.getMessage()) for record in caplog.records
            if record.name == "emsi.telemetry"]


def test_classical_and_agent_correlation_and_privacy(monkeypatch, caplog):
    private = "private-example-conversation-text"
    document = {"source": "Brochure-EMSI.pdf", "page": 9, "score": .8, "content": "Genie Civil"}

    @observability.observe("document_retrieval")
    def retrieve(*args, **kwargs):
        return [document]

    monkeypatch.setattr(isolated_retriever, "search_documents_isolated", retrieve)
    monkeypatch.setenv("EMSI_LANGSMITH_TELEMETRY", "false")
    main.get_cached_rag_answer.cache_clear()
    with caplog.at_level(logging.INFO):
        main.chat(main.ChatRequest(question=private))
        agent_service.run_agent(private, use_llm=False, use_react=False, use_mcp=True)
    events = records(caplog)
    classical = next(e for e in events if e["operation"] == "classical_chat")
    agent = next(e for e in events if e["operation"] == "agent_request")
    assert classical["correlation_id"] != agent["correlation_id"]
    assert any(e["operation"] == "document_retrieval" and e["correlation_id"] == classical["correlation_id"] for e in events)
    assert any(e["operation"] == "document_retrieval" and e["correlation_id"] == agent["correlation_id"] for e in events)
    tool = next(e for e in events if e["operation"] == "agent_tool")
    assert tool["correlation_id"] == agent["correlation_id"]
    assert tool["tool"] == "search_documents" and tool["latency_ms"] >= 0
    assert agent["iterations"] == 1 and agent["tool_calls"] == 1
    assert private not in caplog.text
    assert observability._correlation.get() is None
    main.get_cached_rag_answer.cache_clear()


def test_allowlisted_fields_and_monitor_failure(monkeypatch, caplog):
    with caplog.at_level(logging.INFO):
        observability.emit("agent_tool", status="private answer", tool="secret token",
                           query="private conversation", errors=["private exception"], latency_ms=1)
    event = records(caplog)[-1]
    assert event["status"] == "error" and event["errors"] == ["other"]
    assert "query" not in event and "tool" not in event
    monkeypatch.setattr(observability.logger, "info", Mock(side_effect=RuntimeError("bad sink")))
    assert observability.observe("classical_chat")(lambda: 42)() == 42
    with pytest.raises(ValueError):
        observability.observe("classical_chat")(lambda: (_ for _ in ()).throw(ValueError("original")))()


def test_rate_limit_correlated(monkeypatch, caplog):
    monkeypatch.setenv("GROQ_API_KEY", "test-only-key")
    monkeypatch.setattr(groq_service.httpx, "post", Mock(return_value=SimpleNamespace(status_code=429)))
    with caplog.at_level(logging.INFO), pytest.raises(groq_service.GroqAPIError):
        groq_service.generate_answer("Question", [{"source": "brochure.pdf", "page": 1, "content": "Evidence"}])
    events = records(caplog)
    rate = next(e for e in events if e["event"] == "rate_limit")
    completed = next(e for e in events if e["event"] == "completed")
    assert rate["http_status"] == 429
    assert rate["correlation_id"] == completed["correlation_id"]
    assert completed["status"] == "error"


def test_langsmith_opt_in_queue_only_safe_fields(monkeypatch, caplog):
    queue = Mock()
    worker = Mock()
    worker.is_alive.return_value = True
    monkeypatch.setattr(observability, "_queue", queue)
    monkeypatch.setattr(observability, "_worker", worker)
    monkeypatch.delenv("EMSI_LANGSMITH_TELEMETRY", raising=False)
    observability.emit("classical_chat", query="private")
    queue.put_nowait.assert_not_called()
    monkeypatch.setenv("EMSI_LANGSMITH_TELEMETRY", "true")
    observability.emit("classical_chat", query="private", latency_ms=12)
    exported = queue.put_nowait.call_args.args[0]
    assert "query" not in exported and exported["latency_ms"] == 12
    queue.put_nowait.side_effect = RuntimeError("queue failure")
    assert observability.observe("classical_chat")(lambda: "unchanged")() == "unchanged"


def test_mlflow_optional_numeric_only(monkeypatch):
    rows = [{"mode": "classical", "phase": "cold", "seconds": 2, "answer": "private",
             "scores": {"correct": True, "citation_accuracy": 1.0}}]
    monkeypatch.delenv("EMSI_MLFLOW_TRACKING", raising=False)
    assert not evaluation_tracking.track_evaluation(rows)
    client = Mock()
    client.get_experiment_by_name.return_value = None
    client.create_experiment.return_value = "experiment"
    client.create_run.return_value = SimpleNamespace(info=SimpleNamespace(run_id="run"))
    factory = Mock(return_value=client)
    monkeypatch.setitem(sys.modules, "mlflow.tracking", SimpleNamespace(MlflowClient=factory))
    monkeypatch.setenv("EMSI_MLFLOW_TRACKING", "true")
    monkeypatch.setenv("EMSI_MLFLOW_TRACKING_URI", "sqlite:///mlflow.db")
    assert evaluation_tracking.track_evaluation(rows)
    assert all(isinstance(call.args[2], (int, float)) for call in client.log_metric.call_args_list)
    assert "private" not in str(client.mock_calls)
    client.log_metric.side_effect = RuntimeError("tracking unavailable")
    assert not evaluation_tracking.track_evaluation(rows)
    monkeypatch.setenv("EMSI_MLFLOW_TRACKING_URI", "https://example.invalid")
    assert not evaluation_tracking.track_evaluation(rows)

def test_langsmith_run_contains_only_completed_metadata(monkeypatch):
    import langsmith

    client = Mock()
    monkeypatch.setattr(langsmith, "Client", Mock(return_value=client))
    record = {"operation": "agent_tool", "correlation_id": "opaque", "latency_ms": 20}
    observability._export_record(record)
    kwargs = client.create_run.call_args.kwargs
    assert kwargs["inputs"] == {} and kwargs["outputs"] == record
    assert (kwargs["end_time"] - kwargs["start_time"]).total_seconds() == .02
