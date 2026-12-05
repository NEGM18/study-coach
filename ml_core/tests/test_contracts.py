"""Contract tests: every predict() must return valid app-shaped output.

Knowledge mastery must satisfy the contract in both stub and v1 mode.
"""

import json
import pickle
from pathlib import Path
from statistics import median
from time import perf_counter_ns
from unittest.mock import patch

import numpy as np
import pandas as pd
import pytest
import yaml
from sklearn.ensemble import HistGradientBoostingClassifier

from ml_core.knowledge import v1
from ml_core.knowledge.features import PRIOR_MEAN, build_features
from ml_core.knowledge.predict import predict_mastery, predict_mastery_stub
from ml_core.schemas import Attempt, Chunk, Segment, Topic, TopicPrediction
from ml_core.speech.predict import transcribe
from ml_core.topics.predict import classify_chunks


@pytest.fixture
def knowledge_history() -> list[Attempt]:
    return [
        Attempt("u1", topic_id=7, question_id=1, attempt_order=1, is_correct=False),
        Attempt("u1", topic_id=7, question_id=2, attempt_order=2, is_correct=True),
        Attempt("u1", topic_id=7, question_id=3, attempt_order=3, is_correct=True),
    ]


@pytest.fixture
def knowledge_bundle(tmp_path: Path) -> tuple[Path, HistGradientBoostingClassifier]:
    # Deliberately use a different order from build_features() and credible scores
    # that differ from the stub so silently falling back cannot pass the v1 tests.
    inputs = pd.DataFrame(
        {
            "prior_wrong": [4.0, 3.0, 1.0, 0.0],
            "topic_correct_rate": [0.17, 0.20, 0.60, 0.83],
            "prior_correct": [0.0, 0.0, 2.0, 4.0],
        }
    )
    estimator = HistGradientBoostingClassifier(min_samples_leaf=1, max_iter=10, random_state=42).fit(
        inputs, [0, 0, 1, 1]
    )
    bundle_dir = tmp_path / "artifact"
    bundle_dir.mkdir()
    (bundle_dir / "model.pkl").write_bytes(pickle.dumps(estimator))
    (bundle_dir / "features.json").write_text(json.dumps(list(inputs.columns)), encoding="utf-8")
    config = tmp_path / "runtime.yaml"
    config.write_text(yaml.safe_dump({"model_path": "artifact/model.pkl"}), encoding="utf-8")
    return config, estimator


@pytest.fixture
def knowledge_v1(
    monkeypatch: pytest.MonkeyPatch, knowledge_bundle: tuple[Path, HistGradientBoostingClassifier]
) -> HistGradientBoostingClassifier:
    config, estimator = knowledge_bundle
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", "v1")
    monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", str(config))
    return estimator


def _estimator_probability(
    estimator: HistGradientBoostingClassifier, history: list[Attempt], topic_id: int
) -> float:
    features = pd.DataFrame([build_features(history, topic_id)], columns=estimator.feature_names_in_)
    return float(estimator.predict_proba(features)[0, 1])


@pytest.mark.parametrize("version", ["stub", "v1", "v2"])
def test_predict_mastery_returns_probability(
    version: str,
    monkeypatch: pytest.MonkeyPatch,
    knowledge_bundle: tuple[Path, HistGradientBoostingClassifier],
    knowledge_history: list[Attempt],
) -> None:
    config, estimator = knowledge_bundle
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", version)
    monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", str(config))

    actual = predict_mastery(knowledge_history, topic_id=7)

    assert isinstance(actual, float)
    assert 0.0 <= actual <= 1.0
    stub = predict_mastery_stub(knowledge_history, topic_id=7)
    if version == "stub":
        assert actual == stub
    else:
        assert actual == pytest.approx(_estimator_probability(estimator, knowledge_history, topic_id=7))
        assert actual != pytest.approx(stub)


@pytest.mark.parametrize("version", ["stub", "v1", "v2"])
def test_predict_mastery_handles_empty_history(
    version: str,
    monkeypatch: pytest.MonkeyPatch,
    knowledge_bundle: tuple[Path, HistGradientBoostingClassifier],
) -> None:
    config, _ = knowledge_bundle
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", version)
    monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", str(config))

    assert predict_mastery([], topic_id=7) == PRIOR_MEAN


def test_unknown_knowledge_version_falls_back_to_stub(
    monkeypatch: pytest.MonkeyPatch,
    caplog: pytest.LogCaptureFixture,
    knowledge_history: list[Attempt],
) -> None:
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", "unavailable")
    monkeypatch.delenv("KNOWLEDGE_MODEL_CONFIG", raising=False)

    assert predict_mastery(knowledge_history, topic_id=7) == predict_mastery_stub(
        knowledge_history, topic_id=7
    )
    assert "unknown version" in caplog.text


@pytest.mark.parametrize(
    ("failure", "cause"),
    [
        ("missing_config", FileNotFoundError),
        ("corrupt_config", yaml.YAMLError),
        ("missing_weights", FileNotFoundError),
        ("corrupt_weights", pickle.UnpicklingError),
    ],
)
def test_broken_knowledge_v1_bundle_raises(
    failure: str,
    cause: type[Exception],
    monkeypatch: pytest.MonkeyPatch,
    knowledge_bundle: tuple[Path, HistGradientBoostingClassifier],
    knowledge_history: list[Attempt],
) -> None:
    config, _ = knowledge_bundle
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", "v1")
    monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", str(config))
    model_file = config.parent / "artifact" / "model.pkl"
    if failure == "missing_config":
        config.unlink()
    elif failure == "corrupt_config":
        config.write_text("model_path: [", encoding="utf-8")
    elif failure == "missing_weights":
        model_file.unlink()
    elif failure == "corrupt_weights":
        model_file.write_bytes(b"not a pickle")

    assert predict_mastery([], topic_id=7) == PRIOR_MEAN
    with pytest.raises(RuntimeError, match="Could not load knowledge model from") as error:
        predict_mastery(knowledge_history, topic_id=7)

    assert str(config) in str(error.value)
    assert isinstance(error.value.__cause__, cause)


@pytest.mark.usefixtures("knowledge_v1")
@pytest.mark.parametrize("probability", [float("nan"), -0.1, 1.1], ids=["nan", "negative", "above-one"])
def test_knowledge_v1_rejects_invalid_probability(
    probability: float, knowledge_history: list[Attempt]
) -> None:
    with (
        patch.object(
            HistGradientBoostingClassifier, "predict_proba", return_value=np.array([[0.0, probability]])
        ),
        pytest.raises(RuntimeError, match="Knowledge model scoring failed") as error,
    ):
        predict_mastery(knowledge_history, topic_id=7)

    assert isinstance(error.value.__cause__, ValueError)


@pytest.mark.usefixtures("knowledge_v1")
def test_knowledge_v1_surfaces_estimator_errors(knowledge_history: list[Attempt]) -> None:
    original_error = ValueError("Estimator could not score this row")
    with (
        patch.object(HistGradientBoostingClassifier, "predict_proba", side_effect=original_error),
        pytest.raises(RuntimeError, match="Knowledge model scoring failed") as error,
    ):
        predict_mastery(knowledge_history, topic_id=7)

    assert error.value.__cause__ is original_error


@pytest.mark.parametrize("config_override", [None, ""], ids=["unset", "empty"])
def test_knowledge_v1_default_config_is_independent_of_working_directory(
    config_override: str | None,
    monkeypatch: pytest.MonkeyPatch,
    tmp_path: Path,
    knowledge_bundle: tuple[Path, HistGradientBoostingClassifier],
    knowledge_history: list[Attempt],
) -> None:
    default_config = Path(__file__).resolve().parents[2] / "ml/knowledge/configs/predict.yaml"
    assert v1.DEFAULT_CONFIG == default_config
    assert default_config.is_file()
    config, estimator = knowledge_bundle
    expected = _estimator_probability(estimator, knowledge_history, topic_id=7)
    bundle = v1._read_bundle(config)
    alternate_cwd = tmp_path / "different-working-directory"
    alternate_cwd.mkdir()
    monkeypatch.chdir(alternate_cwd)
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", "v1")
    if config_override is None:
        monkeypatch.delenv("KNOWLEDGE_MODEL_CONFIG", raising=False)
    else:
        monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", config_override)

    v1._load_bundle.cache_clear()
    try:
        with patch.object(v1, "_read_bundle", return_value=bundle) as read:
            assert predict_mastery(knowledge_history, topic_id=7) == pytest.approx(expected)
        read.assert_called_once_with(default_config)
    finally:
        v1._load_bundle.cache_clear()


def test_knowledge_v1_loads_weights_once(
    knowledge_v1: HistGradientBoostingClassifier, knowledge_history: list[Attempt]
) -> None:
    expected = _estimator_probability(knowledge_v1, knowledge_history, topic_id=7)
    with patch("ml_core.knowledge.v1.pickle.load", wraps=pickle.load) as load:
        for _ in range(3):
            assert predict_mastery(knowledge_history, topic_id=7) == pytest.approx(expected)

    assert load.call_count == 1


def test_knowledge_v1_warm_median_with_500_attempts(knowledge_v1: HistGradientBoostingClassifier) -> None:
    history = [
        Attempt("u1", topic_id=i % 9 + 1, question_id=i, attempt_order=i, is_correct=i % 2 == 0)
        for i in range(1, 501)
    ]
    expected = _estimator_probability(knowledge_v1, history, topic_id=7)
    assert predict_mastery(history, topic_id=7) == pytest.approx(expected)
    samples = []
    for _ in range(25):
        start = perf_counter_ns()
        predict_mastery(history, topic_id=7)
        samples.append(perf_counter_ns() - start)

    median_ms = median(samples) / 1_000_000
    assert median_ms < 100, f"Warm median prediction took {median_ms:.2f} ms"


def test_transcribe_returns_ordered_segments(tmp_path):
    fixture = "tests/fixtures/speech_sample_01.flac"
    segments = transcribe(fixture)
    assert all(isinstance(s, Segment) for s in segments)
    assert all(s.start_s < s.end_s for s in segments)
    assert [s.start_s for s in segments] == sorted(s.start_s for s in segments)


def test_classify_chunks_returns_one_known_topic_per_chunk():
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [
        Chunk("c1", 10, 3, "a node points to the next node"),
        Chunk("c2", 10, 4, "left and right child"),
    ]
    preds = classify_chunks(chunks, topics)
    assert [p.chunk_id for p in preds] == ["c1", "c2"]
    assert all(isinstance(p, TopicPrediction) and p.topic_id in {1, 2} for p in preds)
    assert all(0.0 <= p.confidence <= 1.0 for p in preds)


def test_knowledge_v2_default_config_names_the_v2_bundle() -> None:
    config = yaml.safe_load(v1.DEFAULT_CONFIG_V2.read_text(encoding="utf-8"))

    assert config["model_path"].endswith("knowledge_model_v2/model.pkl")
