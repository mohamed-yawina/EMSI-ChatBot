import importlib.util
from pathlib import Path

import pytest

spec = importlib.util.spec_from_file_location("evaluate_rag", Path(__file__).resolve().parents[1] / "scripts" / "evaluate_rag.py")
evaluation = importlib.util.module_from_spec(spec)
spec.loader.exec_module(evaluation)


def test_rank_metrics_unique_and_cutoffs():
    ranked = ["a", "a", "x", "b", "y", "z", "c"]
    metrics = evaluation.ranking_metrics(ranked, ["a", "b", "c"])
    assert metrics["recall@5"] == pytest.approx(2 / 3)
    assert metrics["ndcg@5"] == pytest.approx(1.5 / (1 + 1 / __import__("math").log2(3) + .5))
    assert metrics["mrr@10"] == 1
    assert evaluation.ranking_metrics(["x"] * 10, ["a"])["mrr@10"] == 0
    assert evaluation.ranking_metrics([], []) is None


def test_verified_lab_asset_not_page_only():
    case = next(c for c in evaluation.CASES if c["id"] == "laboratories")
    sources = [{"source": "Brochure-EMSI.pdf", "page": 31}]
    scores = evaluation.score_response(case, "", sources, [{"url": "/images/page_31_image_1.jpeg"}])
    assert scores["image_relevance"] == 0 and not scores["correct"]
    scores = evaluation.score_response(case, "", sources, [{"url": "/images/page_31_image_2.jpeg"}])
    assert scores["image_relevance"] == 1 and scores["correct"]
