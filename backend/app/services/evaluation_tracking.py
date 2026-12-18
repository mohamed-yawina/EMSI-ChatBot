"""Optional local MLflow export of benchmark aggregates only."""

import math
import os
from urllib.parse import urlsplit


def evaluation_metrics(rows):
    metrics = {}
    for mode in ("classical", "agentic"):
        selected = [row for row in rows if row.get("mode") == mode]
        metrics[f"{mode}.requests"] = len(selected)
        for phase in ("cold", "warm"):
            phase_rows = [row for row in selected if row.get("phase") == phase]
            fields = {
                "latency_seconds": [row.get("seconds") for row in phase_rows],
                "recall_at_5": [(row.get("ranking") or {}).get("recall@5") for row in phase_rows],
                "ndcg_at_5": [(row.get("ranking") or {}).get("ndcg@5") for row in phase_rows],
                "mrr_at_10": [(row.get("ranking") or {}).get("mrr@10") for row in phase_rows],
            }
            for name in ("correct", "citation_accuracy", "refusal_quality", "image_relevance"):
                fields[name] = [(row.get("scores") or {}).get(name) for row in phase_rows]
            for name, values in fields.items():
                numeric = [float(value) for value in values
                           if type(value) in (int, float, bool) and math.isfinite(value)]
                if numeric:
                    metrics[f"{mode}.{phase}.{name}"] = sum(numeric) / len(numeric)
    return metrics


def track_evaluation(rows):
    """Track numeric aggregates only, if an optional local MLflow SDK is installed."""
    if os.getenv("EMSI_MLFLOW_TRACKING", "").strip().lower() not in {"1", "true", "yes"}:
        return False
    try:
        uri = os.getenv("EMSI_MLFLOW_TRACKING_URI", "sqlite:///mlflow.db")
        parsed = urlsplit(uri)
        if parsed.scheme not in {"sqlite", "file", "http", "https"}:
            return False
        if parsed.scheme in {"http", "https"} and parsed.hostname not in {"localhost", "127.0.0.1", "::1"}:
            return False
        if parsed.username or parsed.password or (parsed.scheme in {"sqlite", "file"} and parsed.netloc):
            return False
        from mlflow.tracking import MlflowClient
        client = MlflowClient(tracking_uri=uri)
        experiment = client.get_experiment_by_name("emsi-rag-evaluation")
        experiment_id = experiment.experiment_id if experiment else client.create_experiment("emsi-rag-evaluation")
        run_id = client.create_run(experiment_id).info.run_id
        try:
            for name, value in evaluation_metrics(rows).items():
                client.log_metric(run_id, name, value)
        except Exception:
            client.set_terminated(run_id, status="FAILED")
            return False
        client.set_terminated(run_id)
        return True
    except Exception:
        return False
