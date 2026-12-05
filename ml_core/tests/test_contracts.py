"""Contract tests: every predict() must return valid app-shaped output.

Knowledge mastery must satisfy the contract in both stub and v1 mode.
"""

import json
import pickle
import time
from pathlib import Path
from statistics import median
from time import perf_counter_ns
from typing import Any
from unittest.mock import patch

import joblib
import numpy as np
import pandas as pd
import pytest
import yaml
from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from ml_core import registry
from ml_core.knowledge import v1
from ml_core.knowledge.features import PRIOR_MEAN, build_features
from ml_core.knowledge.predict import predict_mastery, predict_mastery_stub
from ml_core.schemas import Attempt, Chunk, Segment, Topic, TopicPrediction
from ml_core.speech.predict import transcribe
from ml_core.topics.features import TopicPairwiseFeaturizer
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


def test_classify_chunks_accepts_custom_config_dict():
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [
        Chunk("c1", 10, 3, "a pointer points to another node"),
        Chunk("c2", 10, 4, "root node with left child and right child"),
    ]
    custom_config = {
        "stub": {"threshold": 0.01},
        "keywords": {
            "Linked lists": ["pointer", "node"],
            "Binary trees": ["root", "child"],
        },
    }
    preds = classify_chunks(chunks, topics, config=custom_config)
    assert len(preds) == 2
    assert preds[0].chunk_id == "c1"
    assert preds[0].topic_id == 1
    assert preds[1].chunk_id == "c2"
    assert preds[1].topic_id == 2


def test_classify_chunks_accepts_config_path(tmp_path):
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [
        Chunk("c1", 10, 3, "linked list node pointer"),
    ]
    cfg_file = tmp_path / "test_cfg.yaml"
    cfg_file.write_text(
        "stub:\n  threshold: 0.02\nkeywords:\n  Linked lists:\n    - pointer\n",
        encoding="utf-8",
    )
    preds = classify_chunks(chunks, topics, config=cfg_file)
    assert len(preds) == 1
    assert preds[0].topic_id == 1


def test_classify_chunks_accepts_external_config():
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [
        Chunk("c1", 10, 3, "a node points to the next node"),
        Chunk("c2", 10, 4, "left and right child"),
    ]
    cfg = {
        "similarity_cutoff": 0.05,
        "topic_keywords": {
            "Linked lists": ["node", "pointer"],
            "Binary trees": ["tree", "child"],
        },
    }
    preds = classify_chunks(chunks, topics, config=cfg)
    assert [p.chunk_id for p in preds] == ["c1", "c2"]
    assert all(isinstance(p, TopicPrediction) and p.topic_id in {1, 2} for p in preds)
    assert all(0.0 <= p.confidence <= 1.0 for p in preds)


def _build_temp_v1_bundle(tmp_path: Path) -> Path:
    topics = [
        Topic(1, 10, "Linked lists", "pointer node next head"),
        Topic(2, 10, "Binary trees", "root left right child"),
    ]
    train_chunks = [
        Chunk("t1", 10, 1, "linked list pointer next node head", topic_id=1),
        Chunk("t2", 10, 2, "binary tree root left child right", topic_id=2),
    ]
    feat = TopicPairwiseFeaturizer(svd_components=2).fit(train_chunks, topics)
    x_mat, _, pairs = feat.transform_pairs(train_chunks, {10: topics}, topics)
    y = [1 if c.topic_id == t.topic_id else 0 for c, t in pairs]
    est = Pipeline([("scaler", StandardScaler()), ("clf", LogisticRegression(random_state=42))])
    est.fit(x_mat, y)
    model_path = tmp_path / "model.joblib"
    joblib.dump(
        {"version": "v1", "featurizer": feat, "estimator": est, "other_threshold": 0.35},
        model_path,
    )
    return model_path


@pytest.mark.parametrize("version", ["stub", "v1"])
def test_classify_chunks_contract_both_versions(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, version: str
) -> None:
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [
        Chunk("c1", 10, 3, "a node points to the next node"),
        Chunk("c2", 10, 4, "left and right child"),
    ]
    cfg: dict[str, Any] = {"stub": {"threshold": 0.01}}
    if version == "v1":
        cfg["v1"] = {"model_path": str(_build_temp_v1_bundle(tmp_path)), "threshold": 0.35}

    monkeypatch.setenv("TOPICS_MODEL_VERSION", version)
    preds = classify_chunks(chunks, topics, config=cfg)
    assert [p.chunk_id for p in preds] == ["c1", "c2"]
    assert all(isinstance(p, TopicPrediction) and p.topic_id in {1, 2} for p in preds)
    assert all(0.0 <= p.confidence <= 1.0 for p in preds)


@pytest.mark.parametrize("version", ["stub", "v1"])
def test_classify_chunks_empty_topics_raises_consistently(tmp_path: Path, version: str) -> None:
    cfg: dict[str, Any] = {}
    if version == "v1":
        cfg["v1"] = {"model_path": str(_build_temp_v1_bundle(tmp_path))}
    predictor = registry.get_predictor("topics", version=version)
    with pytest.raises(ValueError, match="Cannot classify chunks without available topics"):
        predictor([Chunk("c1", 10, 1, "some lecture content")], [], config=cfg)


def test_classify_chunks_v1_40_chunk_latency_under_5s(tmp_path: Path) -> None:
    model_path = _build_temp_v1_bundle(tmp_path)
    topics = [
        Topic(i, 10, f"Topic {i}", "linked list pointer binary tree node root child") for i in range(1, 14)
    ]
    chunks = [Chunk(f"c{i}", 10, 1, f"linked list pointer node {i} traversal") for i in range(40)]
    cfg = {"v1": {"model_path": str(model_path), "threshold": 0.35}}
    predictor = registry.get_predictor("topics", version="v1")
    t0 = time.perf_counter()
    preds = predictor(chunks, topics, config=cfg)
    elapsed = time.perf_counter() - t0
    assert len(preds) == 40
    assert elapsed < 5.0, f"Expected <5s for 40 chunks on CPU, took {elapsed:.3f}s"


def test_classify_chunks_v1_fails_loudly_when_missing_or_broken(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Configured v1 must fail loudly instead of silently degrading to the stub."""
    from ml_core.topics import features

    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    chunks = [Chunk("c1", 10, 3, "a linked list node pointer")]
    monkeypatch.setenv("TOPICS_MODEL_VERSION", "v1")

    with pytest.raises(FileNotFoundError):
        classify_chunks(chunks, topics, config={"v1": {"model_path": str(tmp_path / "missing.joblib")}})

    model_path = _build_temp_v1_bundle(tmp_path)
    bundle = joblib.load(model_path)
    bundle["featurizer"].use_e5_embeddings = True
    joblib.dump(bundle, model_path)

    with pytest.raises(FileNotFoundError, match="Bundled E5 encoder"):
        classify_chunks(chunks, topics, config={"v1": {"model_path": str(model_path)}})

    (tmp_path / "e5_encoder").mkdir()
    features._get_cached_e5_encoder.cache_clear()
    monkeypatch.setattr(
        features,
        "_get_cached_e5_encoder",
        lambda _name: (_ for _ in ()).throw(ImportError("no sentence_transformers installed")),
    )
    with pytest.raises(RuntimeError, match="E5 encoder"):
        classify_chunks(chunks, topics, config={"v1": {"model_path": str(model_path)}})


def test_classify_chunks_loads_default_config_outside_repo_root(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Default topics_config.yaml must resolve relative to repo root from any CWD."""
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("TOPICS_MODEL_VERSION", "stub")
    topics = [Topic(1, 10, "Linked lists"), Topic(2, 10, "Binary trees")]
    preds = classify_chunks([Chunk("c1", 10, 3, "linked list pointer node")], topics)
    assert len(preds) == 1 and preds[0].topic_id == 1


def test_smooth_lecture_pair_scores_respects_lecture_boundaries() -> None:
    """Within-lecture smoothing must never bleed across distinct lecture_ids."""
    import numpy as np

    from ml_core.topics.predict import smooth_lecture_pair_scores

    t1, t2 = Topic(1, 10, "T1"), Topic(2, 10, "T2")
    chunks = [
        Chunk("c1", 10, 101, "a", slide_no=1),
        Chunk("c2", 10, 101, "b", slide_no=2),
        Chunk("c3", 10, 102, "c", slide_no=1),
    ]
    pairs = [
        (chunks[0], t1),
        (chunks[0], t2),
        (chunks[1], t1),
        (chunks[1], t2),
        (chunks[2], t1),
        (chunks[2], t2),
    ]
    g = np.array([0, 0, 1, 1, 2, 2])
    probs = np.array([0.9, 0.1, 0.2, 0.8, 0.99, 0.01])
    out = smooth_lecture_pair_scores(chunks, g, pairs, probs, smoothing_alpha=0.3, neighbor_weight=0.7)
    assert out[4] == pytest.approx(0.99)
    assert out[5] == pytest.approx(0.01)
    assert out[0] != pytest.approx(0.9)


def test_smoothing_keeps_other_local_and_raw_fallback_guard() -> None:
    """Smoothing keeps 'other' local to each slide and guards confident raw domain scores."""
    import numpy as np

    from ml_core.topics.predict import select_predictions_from_pair_scores, smooth_lecture_pair_scores

    d1, d2, d3 = Topic(1, 10, "Topic A"), Topic(2, 10, "Topic B"), Topic(3, 10, "Topic C")
    other = Topic(4, 10, "other")
    topics = [d1, d2, d3, other]
    chunks = [
        Chunk("c0", 10, 101, "outline slide", slide_no=1),
        Chunk("c1", 10, 101, "strong domain slide", slide_no=2),
    ]
    pairs = [(c, t) for c in chunks for t in topics]
    g = np.array([0, 0, 0, 0, 1, 1, 1, 1])
    # c0 is clearly 'other'; c1 has strong raw domain score (0.80) that L1 shrinks < 0.70.
    probs = np.array([0.15, 0.10, 0.05, 0.90, 0.80, 0.60, 0.50, 0.45])

    smoothed = smooth_lecture_pair_scores(
        chunks, g, pairs, probs, smoothing_alpha=0.5, neighbor_weight=0.7, normalize_domain_probs=True
    )
    assert smoothed[3] == pytest.approx(0.90)
    assert smoothed[7] == pytest.approx(0.45)

    preds = select_predictions_from_pair_scores(
        chunks,
        g,
        pairs,
        probs,
        other_threshold=0.70,
        smoothing_alpha=0.5,
        neighbor_weight=0.7,
        normalize_domain_probs=True,
    )
    assert preds[0].topic_id == 4
    assert preds[1].topic_id == 1
