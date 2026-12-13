"""Unit tests for Model C GroupSoftmaxLinearRanker, TopicCaruanaEnsemble, and Carry-Through Viterbi."""

from pathlib import Path

import joblib
import numpy as np
import pytest
from sklearn.isotonic import IsotonicRegression
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from ml_core.schemas import Chunk, Topic, TopicPrediction
from ml_core.topics.ensemble import (
    GroupSoftmaxLinearRanker,
    TopicCaruanaEnsemble,
    build_group_slices,
    decode_viterbi_carry_through,
)
from ml_core.topics.features import TopicPairwiseFeaturizer
from ml_core.topics.predict import classify_chunks


def test_group_softmax_ranker_probabilities_sum_to_one_per_chunk() -> None:
    """GroupSoftmaxLinearRanker must assign normalized simplex probabilities per chunk group."""
    rng = np.random.default_rng(42)
    x = rng.normal(size=(9, 5))
    gids = np.array([0, 0, 0, 1, 1, 1, 2, 2, 2], dtype=np.int64)
    y = np.array([1, 0, 0, 0, 1, 0, 0, 0, 1], dtype=np.int64)
    x[y == 1, 0] += 3.0

    ranker = GroupSoftmaxLinearRanker(l2_reg=0.1).fit(x, y, gids)
    probs = ranker.predict_group_proba(x, gids)
    for s, e in build_group_slices(gids):
        assert float(np.sum(probs[s:e])) == pytest.approx(1.0, abs=1e-6)
    assert int(np.argmax(probs[0:3])) == 0
    assert int(np.argmax(probs[3:6])) == 1
    assert int(np.argmax(probs[6:9])) == 2


def test_group_softmax_raises_before_fit() -> None:
    ranker = GroupSoftmaxLinearRanker()
    with pytest.raises(RuntimeError, match="must be fitted"):
        ranker.decision_logits(np.zeros((2, 3)))


def test_viterbi_suppresses_isolated_ghost_topic_and_preserves_other_slide() -> None:
    """Carry-through Viterbi must keep domain continuity across an intervening 'other' slide
    and suppress a 1-slide noisy ghost topic while keeping lecture_id boundaries disjoint.
    """
    t_sched = Topic(204, 2, "CPU Scheduling")
    t_mem = Topic(209, 2, "Virtual Memory")
    t_other = Topic(213, 2, "other")
    cands = [t_sched, t_mem, t_other]

    chunks = [
        Chunk("s1", 2, 201, "sched 1", slide_no=1),
        Chunk("s2", 2, 201, "outline", slide_no=2),
        Chunk("s3", 2, 201, "noisy blip", slide_no=3),
        Chunk("s4", 2, 201, "sched 4", slide_no=4),
        Chunk("m1", 2, 202, "separate lecture memory", slide_no=1),
    ]
    pairs = [(c, t) for c in chunks for t in cands]
    gids = np.array([i for i in range(len(chunks)) for _ in cands], dtype=np.int64)
    # Slide 1: strong Scheduling; Slide 2: strong 'other'; Slide 3: weak Virtual Memory blip;
    # Slide 4: strong Scheduling; Lecture 202 (single slide): strong Virtual Memory.
    probs = np.array(
        [
            0.88,
            0.07,
            0.05,
            0.08,
            0.07,
            0.85,
            0.38,
            0.54,
            0.08,
            0.90,
            0.05,
            0.05,
            0.05,
            0.90,
            0.05,
        ],
        dtype=np.float64,
    )

    preds = decode_viterbi_carry_through(
        chunks,
        gids,
        pairs,
        probs,
        switch_penalty=4.0,
        other_bias=0.0,
        local_kernel_alpha=0.25,
        bookend_other_bonus=0.0,
        posterior_temperature=1.0,
    )
    assert isinstance(preds, list)
    assert [p.topic_id for p in preds] == [204, 213, 204, 204, 209]
    assert all(0.0 <= p.confidence <= 1.0 for p in preds)


def test_classify_chunks_v1_with_caruana_viterbi_bundle(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """End-to-end contract test for classify_chunks_v1 using TopicCaruanaEnsemble + Viterbi."""
    topics = [
        Topic(1, 10, "Linked lists", "pointer node next head"),
        Topic(2, 10, "Binary trees", "root left right child"),
        Topic(3, 10, "other", "syllabus outline grading"),
    ]
    train_chunks = [
        Chunk("t1", 10, 1, "linked list pointer next node head", slide_no=1, topic_id=1),
        Chunk("t2", 10, 2, "binary tree root left child right", slide_no=1, topic_id=2),
        Chunk("t3", 10, 3, "course syllabus outline grading policy", slide_no=1, topic_id=3),
    ]
    feat = TopicPairwiseFeaturizer(svd_components=2).fit(train_chunks, topics)
    x_mat, gids, pairs = feat.transform_pairs(train_chunks, {10: topics}, topics)
    y_pair = np.array([1 if c.topic_id == t.topic_id else 0 for c, t in pairs], dtype=np.int64)

    gs = GroupSoftmaxLinearRanker(l2_reg=0.5).fit(x_mat, y_pair, gids)
    lr = Pipeline([("scaler", StandardScaler()), ("clf", LogisticRegression(random_state=42))]).fit(
        x_mat, y_pair
    )
    iso = IsotonicRegression(y_min=0.01, y_max=0.99, out_of_bounds="clip").fit(
        np.array([0.2, 0.5, 0.9]), np.array([0.0, 0.5, 1.0])
    )
    ens = TopicCaruanaEnsemble({"gs": gs, "lr": lr}, {"gs": 0.6, "lr": 0.4}, confidence_calibrator=iso)

    model_path = tmp_path / "model.joblib"
    joblib.dump(
        {
            "version": "v1",
            "decoder_mode": "viterbi_carry_through",
            "featurizer": feat,
            "estimator": ens,
            "confidence_calibrator": iso,
            "switch_penalty": 5.0,
            "other_bias": 0.0,
            "local_kernel_alpha": 0.3,
            "bookend_other_bonus": 0.0,
            "posterior_temperature": 1.0,
        },
        model_path,
    )
    monkeypatch.setenv("TOPICS_MODEL_VERSION", "v1")
    eval_chunks = [
        Chunk("e1", 10, 50, "linked list pointer node next", slide_no=1),
        Chunk("e2", 10, 50, "linked list head node traversal", slide_no=2),
    ]
    preds = classify_chunks(eval_chunks, topics, config={"v1": {"model_path": str(model_path)}})
    assert [p.chunk_id for p in preds] == ["e1", "e2"]
    assert all(isinstance(p, TopicPrediction) and p.topic_id == 1 for p in preds)
    assert all(0.0 <= p.confidence <= 1.0 for p in preds)
