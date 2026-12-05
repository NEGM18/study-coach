"""Tests for the Model A evaluator (W2-09, issue #43)."""

import json
import math
import pickle
from pathlib import Path

import numpy as np
import pandas as pd
import pytest
from sklearn.linear_model import LogisticRegression

from ml.knowledge.scripts.evaluate import (
    assert_no_leakage,
    calibration_table,
    compute_metrics,
    gate_lines,
    predict_trained,
)
from ml_core.knowledge.v1 import read_model


def _write_bundle(tmp_path: Path, features: list[str], frame: pd.DataFrame, labels: list[int]) -> Path:
    model = LogisticRegression(random_state=42).fit(frame.loc[:, features], labels)
    model_path = tmp_path / "model.pkl"
    model_path.write_bytes(pickle.dumps(model))
    (tmp_path / "features.json").write_text(json.dumps(features), encoding="utf-8")
    return model_path


def test_metrics_match_hand_calculations() -> None:
    """(y, p) = (1,.9) (1,.8) (1,.4) (0,.3) (0,.2) (0,.1): every positive outranks every negative."""
    y_true = np.array([1, 1, 1, 0, 0, 0])
    y_prob = np.array([0.9, 0.8, 0.4, 0.3, 0.2, 0.1])

    metrics = compute_metrics(y_true, y_prob)

    hand_log_loss = -np.mean(
        [math.log(p) if y else math.log(1 - p) for y, p in zip(y_true, y_prob, strict=True)]
    )
    assert metrics["auc"] == pytest.approx(1.0)
    assert metrics["accuracy"] == pytest.approx(5 / 6)
    assert metrics["log_loss"] == pytest.approx(hand_log_loss)
    # Six bins of one answer each; gaps .1 .2 .6 .3 .2 .1 -> mean 1.5 / 6.
    assert metrics["ece"] == pytest.approx(1.5 / 6)


def test_ece_weights_each_bin_by_its_share_of_predictions() -> None:
    """Five answers at 0.05 (all wrong) and one at 0.55 (right): (5*0.05 + 1*0.45) / 6."""
    y_true = np.array([0, 0, 0, 0, 0, 1])
    y_prob = np.array([0.05, 0.05, 0.05, 0.05, 0.05, 0.55])

    assert compute_metrics(y_true, y_prob)["ece"] == pytest.approx((5 * 0.05 + 0.45) / 6)


def test_calibration_table_counts_and_edges() -> None:
    table = calibration_table(np.array([0, 1, 1, 0]), np.array([0.0, 0.95, 1.0, 0.12]))

    assert table["bin"].tolist() == [0, 1, 9]
    assert table["count"].tolist() == [1, 1, 2]
    assert table.loc[table["bin"] == 9, "frac_pos"].item() == pytest.approx(1.0)
    assert table["count"].sum() == 4


def test_v1_uses_bundle_feature_order_and_runtime_prior(tmp_path: Path) -> None:
    frame = pd.DataFrame(
        {
            "prior_correct": [0.0, 8.0, 3.0, 5.0],
            "prior_wrong": [0.0, 1.0, 4.0, 2.0],
            "topic_correct_rate": [0.5, 0.8, 0.5, 0.7],
            "history_length": [0, 12, 9, 7],
        }
    )
    features = ["topic_correct_rate", "prior_correct"]
    bundle = read_model(_write_bundle(tmp_path, features, frame, [0, 1, 0, 1]))

    result = predict_trained(frame, bundle)

    expected = bundle.model.predict_proba(frame.loc[:, features])[:, 1]
    assert result[0] == 0.5  # first attempt: runtime returns the prior without the model
    np.testing.assert_allclose(result[1:], expected[1:])


def test_v1_loader_rejects_an_invalid_feature_list(tmp_path: Path) -> None:
    frame = pd.DataFrame({"prior_correct": [0.0, 1.0]})
    model_path = _write_bundle(tmp_path, ["prior_correct"], frame, [0, 1])
    (tmp_path / "features.json").write_text('["prior_correct", "prior_correct"]', encoding="utf-8")

    with pytest.raises(ValueError, match="features.json"):
        read_model(model_path)


def test_assert_no_leakage_fails_when_a_student_is_in_two_splits() -> None:
    df = pd.DataFrame({"user_id": ["a", "a", "b"], "split": ["train", "test", "test"]})

    with pytest.raises(AssertionError, match="1 student"):
        assert_no_leakage(df)


@pytest.mark.parametrize(("v1_auc", "verdict"), [(0.80, "PASS"), (0.72, "FAIL")])
def test_gate_requires_v1_to_beat_stub_and_pfa(v1_auc: float, verdict: str) -> None:
    metrics = {"stub": {"auc": 0.70}, "pfa": {"auc": 0.73}, "v1": {"auc": v1_auc}}

    assert f"**v1 {verdict}**" in "\n".join(gate_lines(metrics))
