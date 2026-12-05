"""Contract tests: every predict() must return valid app-shaped output.

All three Week 1 stubs exist, so every contract test must pass.
"""

import time
from pathlib import Path
from typing import Any

import joblib
import pytest
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from ml_core import registry
from ml_core.knowledge.predict import predict_mastery
from ml_core.schemas import Attempt, Chunk, Segment, Topic, TopicPrediction
from ml_core.speech.predict import transcribe
from ml_core.topics.features import TopicPairwiseFeaturizer
from ml_core.topics.predict import classify_chunks


def test_predict_mastery_returns_probability():
    history = [
        Attempt(user_id="u1", topic_id=7, question_id=1, attempt_order=1, is_correct=False),
        Attempt(user_id="u1", topic_id=7, question_id=2, attempt_order=2, is_correct=True),
    ]
    p = predict_mastery(history, topic_id=7)
    assert 0.0 <= p <= 1.0


def test_predict_mastery_handles_empty_history():
    assert 0.0 <= predict_mastery([], topic_id=7) <= 1.0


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
