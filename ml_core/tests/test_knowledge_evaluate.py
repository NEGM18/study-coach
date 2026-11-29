"""Tests for evaluation with the v1 knowledge model bundle."""

import json
import pickle
from pathlib import Path

import numpy as np
import pandas as pd
import pytest
from sklearn.linear_model import LogisticRegression

from ml.knowledge.scripts.evaluate import predict_v1_frame


def test_v1_uses_only_the_bundle_features_in_order(tmp_path: Path) -> None:
    frame = pd.DataFrame(
        {
            "prior_correct": [1.0, 8.0, 3.0, 5.0],
            "question_correct_rate": [0.2, 0.8, 0.4, 0.5],
            "topic_correct_rate": [0.4, 0.8, 0.5, 0.7],
        }
    )
    features = ["topic_correct_rate", "prior_correct"]
    model = LogisticRegression(random_state=42).fit(frame.loc[:, features], [0, 1, 0, 1])
    model_path = tmp_path / "model.pkl"
    model_path.write_bytes(pickle.dumps(model))
    (tmp_path / "features.json").write_text(json.dumps(features), encoding="utf-8")

    result = predict_v1_frame(frame, str(model_path))

    np.testing.assert_allclose(result, model.predict_proba(frame.loc[:, features])[:, 1])


def test_v1_skips_only_when_no_path_is_configured(tmp_path: Path) -> None:
    assert predict_v1_frame(pd.DataFrame(), None) is None

    with pytest.raises(FileNotFoundError, match="model.pkl"):
        predict_v1_frame(pd.DataFrame(), str(tmp_path / "model.pkl"))


def test_v1_rejects_an_invalid_feature_list(tmp_path: Path) -> None:
    model_path = tmp_path / "model.pkl"
    model_path.write_bytes(pickle.dumps(LogisticRegression()))
    (tmp_path / "features.json").write_text('["prior_correct", "prior_correct"]', encoding="utf-8")

    with pytest.raises(ValueError, match="features.json"):
        predict_v1_frame(pd.DataFrame(), str(model_path))
