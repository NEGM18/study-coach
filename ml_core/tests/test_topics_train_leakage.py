"""Strict zero-leakage and determinism tests for Model C pairwise training."""

import json
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
import pytest

from ml.topics.scripts.train import train_from_config
from ml_core.schemas import Chunk, Topic
from ml_core.text_normalize import normalize_for_training
from ml_core.topics.clean import assert_zero_cross_split_duplicates, assert_zero_lecture_overlap
from ml_core.topics.features import TopicPairwiseFeaturizer


def _make_synthetic_dataset(
    path: Path,
    corrupt_test_labels: bool = False,
) -> tuple[Path, Path]:
    seed_path = path / "seed_topics.json"
    seed_payload = {
        "topics": [
            {
                "topic_id": 901,
                "course_id": 9,
                "name": "Process Scheduling",
                "description": "CPU burst queues round robin ready queue priority dispatcher",
            },
            {
                "topic_id": 902,
                "course_id": 9,
                "name": "Virtual Memory",
                "description": "Page table frame tlb page fault thrashing swap allocation",
            },
            {
                "topic_id": 903,
                "course_id": 9,
                "name": "other",
                "description": "Syllabus title slide outline grading policy references",
            },
        ]
    }
    seed_path.write_text(json.dumps(seed_payload), encoding="utf-8")

    # 10 train chunks across lectures 901, 902; 4 val chunks (lec 903); 4 test chunks (lec 904).
    rows = [
        ("tr1", 9, 901, 1, "cpu scheduler ready queue dispatches processes round robin", 901, "train"),
        ("tr2", 9, 901, 2, "priority scheduling quantum burst preemptive dispatcher context", 901, "train"),
        ("tr3", 9, 901, 3, "short term scheduler selects process from ready queue", 901, "train"),
        ("tr4", 9, 902, 1, "virtual memory page table maps pages into physical frames", 902, "train"),
        ("tr5", 9, 902, 2, "translation lookaside buffer tlb handles page fault swap", 902, "train"),
        ("tr6", 9, 902, 3, "demand paging replacement causes thrashing if frames insufficient", 902, "train"),
        ("tr7", 9, 905, 1, "multilevel feedback queue cpu scheduling turnaround waiting time", 901, "train"),
        ("tr8", 9, 906, 1, "inverted page table segmented virtual address translation frame", 902, "train"),
        ("tr9", 9, 905, 2, "course outline grading homework policy schedule welcome", 903, "train"),
        ("tr10", 9, 906, 2, "textbook references bibliography thank you questions office", 903, "train"),
        ("va1", 9, 903, 1, "dispatcher ready queue burst scheduling quantum algorithm", 901, "val"),
        ("va2", 9, 903, 2, "page replacement frame tlb virtual page fault table", 902, "val"),
        ("va3", 9, 903, 3, "round robin scheduler priority ready queue execution", 901, "val"),
        ("va4", 9, 903, 4, "lecture syllabus outline grading scheme policies", 903, "val"),
        (
            "te1",
            9,
            904,
            1,
            "poisoned adversarial text completely altered"
            if corrupt_test_labels
            else "cpu burst quantum scheduler priority queue",
            903 if corrupt_test_labels else 901,
            "test",
        ),
        (
            "te2",
            9,
            904,
            2,
            "another poisoned unrelated token string"
            if corrupt_test_labels
            else "virtual memory page fault replacement tlb",
            901 if corrupt_test_labels else 902,
            "test",
        ),
    ]
    df = pd.DataFrame(
        [
            {
                "chunk_id": cid,
                "course_id": co,
                "lecture_id": lec,
                "text": normalize_for_training(txt),
                "slide_no": s,
                "lang": "en",
                "topic_id": tid,
                "split": sp,
            }
            for cid, co, lec, s, txt, tid, sp in rows
        ]
    )
    parquet_path = path / "dataset.parquet"
    df.to_parquet(parquet_path, index=False)
    return parquet_path, seed_path


def _tiny_train_cfg(parquet_path: Path, seed_path: Path, out_dir: Path) -> dict[str, Any]:
    return {
        "seed": 42,
        "dataset_path": str(parquet_path),
        "seed_topics_path": str(seed_path),
        "output_dir": str(out_dir),
        "model_filename": "model.joblib",
        "metadata_filename": "metadata.json",
        "similarity_threshold": 0.90,
        "group_cv_folds": 2,
        "max_train_eval_gap": 0.50,
        "features": {
            "svd_components": 8,
            "word_ngram_max": 2,
            "char_ngram_min": 3,
            "char_ngram_max": 4,
            "min_df": 1,
            "use_e5_embeddings": False,
        },
        "other_threshold_grid": [0.25, 0.50],
        "models": {
            "random_forest": {"n_estimators": [20], "max_depth": [4], "class_weight": ["balanced"]},
            "logistic_regression": {"C": [1.0], "max_iter": [200], "class_weight": ["balanced"]},
            "linear_svc_calibrated": {"C": [1.0], "max_iter": [1000], "calibration_method": "sigmoid"},
            "mlp_classifier": {"hidden_layer_sizes": [[16]], "max_iter": [300]},
        },
    }


def _strip_latency(summary: dict[str, Any]) -> dict[str, Any]:
    cleaned = json.loads(json.dumps(summary))
    cleaned["winner"].pop("latency_40_chunks_s", None)
    for row in cleaned["benchmark"]:
        row.pop("latency_40_chunks_s", None)
    return cleaned


def test_deterministic_ten_chunk_training(tmp_path: Path) -> None:
    parquet_path, seed_path = _make_synthetic_dataset(tmp_path)
    out1, out2 = tmp_path / "run1", tmp_path / "run2"
    topics_cfg = {
        "keywords": {
            "Process Scheduling": ["scheduler", "quantum", "ready queue"],
            "Virtual Memory": ["page table", "tlb", "frame"],
        }
    }
    s1 = train_from_config(_tiny_train_cfg(parquet_path, seed_path, out1), topics_cfg)
    s2 = train_from_config(_tiny_train_cfg(parquet_path, seed_path, out2), topics_cfg)
    assert _strip_latency(s1) == _strip_latency(s2)

    b1 = joblib.load(out1 / "model.joblib")
    b2 = joblib.load(out2 / "model.joblib")
    assert b1["model_name"] == b2["model_name"]
    assert b1["other_threshold"] == b2["other_threshold"]


def test_train_pipeline_never_depends_on_test_split(tmp_path: Path) -> None:
    """Mutating split=='test' texts & labels must yield identical trained artifacts."""
    clean_dir, dirty_dir = tmp_path / "clean", tmp_path / "dirty"
    clean_dir.mkdir()
    dirty_dir.mkdir()
    p_clean, s_clean = _make_synthetic_dataset(clean_dir, corrupt_test_labels=False)
    p_dirty, s_dirty = _make_synthetic_dataset(dirty_dir, corrupt_test_labels=True)

    topics_cfg = {"keywords": {"Process Scheduling": ["scheduler"], "Virtual Memory": ["page"]}}
    res_clean = train_from_config(_tiny_train_cfg(p_clean, s_clean, clean_dir / "out"), topics_cfg)
    res_dirty = train_from_config(_tiny_train_cfg(p_dirty, s_dirty, dirty_dir / "out"), topics_cfg)
    assert _strip_latency(res_clean) == _strip_latency(res_dirty)


def test_zero_lecture_overlap_and_duplicate_guards_enforced() -> None:
    df_leak_lec = pd.DataFrame(
        [
            {
                "chunk_id": "1",
                "course_id": 1,
                "lecture_id": 101,
                "text": "alpha beta gamma delta epsilon",
                "split": "train",
            },
            {
                "chunk_id": "2",
                "course_id": 1,
                "lecture_id": 101,
                "text": "zeta eta theta iota kappa",
                "split": "test",
            },
        ]
    )
    with pytest.raises(AssertionError, match="data leakage detected"):
        assert_zero_lecture_overlap(df_leak_lec)

    df_dup = pd.DataFrame(
        [
            {
                "chunk_id": "1",
                "course_id": 1,
                "lecture_id": 101,
                "text": "operating system process scheduler queue dispatch",
                "split": "train",
            },
            {
                "chunk_id": "2",
                "course_id": 1,
                "lecture_id": 102,
                "text": "operating system process scheduler queue dispatch",
                "split": "val",
            },
        ]
    )
    with pytest.raises(AssertionError, match="(?i)duplicate"):
        assert_zero_cross_split_duplicates(df_dup, similarity_threshold=0.90)


def test_pairwise_features_ignore_metadata_and_topic_ids() -> None:
    """Shifting chunk_id, lecture_id, slide_no, and topic_id must not change features."""
    topics_a = [
        Topic(1, 1, "Process Scheduling", "cpu burst ready queue scheduler"),
        Topic(2, 1, "other", "outline grading logistics"),
    ]
    topics_b = [
        Topic(777, 1, "Process Scheduling", "cpu burst ready queue scheduler"),
        Topic(888, 1, "other", "outline grading logistics"),
    ]
    chunks_a = [Chunk("c_orig_1", 1, 101, "cpu scheduler ready queue dispatches processes", slide_no=3)]
    chunks_b = [Chunk("c_renamed_99", 1, 999, "cpu scheduler ready queue dispatches processes", slide_no=42)]

    feat = TopicPairwiseFeaturizer(svd_components=2).fit(chunks_a, topics_a)
    x_a, _, _ = feat.transform_pairs(chunks_a, {1: topics_a}, topics_a)
    x_b, _, _ = feat.transform_pairs(chunks_b, {1: topics_b}, topics_b)
    assert np.allclose(x_a, x_b)


def test_featurizer_transform_does_not_refit_on_eval() -> None:
    topics = [
        Topic(1, 1, "Arrays", "Contiguous indexed memory"),
        Topic(2, 1, "Trees", "Hierarchical nodes leaves"),
    ]
    train_chunks = [
        Chunk("c1", 1, 10, "array elements index contiguous memory"),
        Chunk("c2", 1, 11, "binary tree root left child right"),
    ]
    feat = TopicPairwiseFeaturizer(svd_components=4).fit(train_chunks, topics)
    assert feat._word_vec is not None and feat._svd is not None
    vocab_before = dict(feat._word_vec.vocabulary_)
    svd_before = feat._svd.components_.copy()

    eval_chunks = [Chunk("e1", 1, 99, "brandnewunseentokenxyzzy appears only in test split")]
    feat.transform_pairs(eval_chunks, {1: topics}, topics)

    assert feat._word_vec.vocabulary_ == vocab_before
    assert "brandnewunseentokenxyzzy" not in feat._word_vec.vocabulary_
    assert np.allclose(feat._svd.components_, svd_before)


def test_processed_v2_parquet_zero_leakage_if_present() -> None:
    v2_path = Path("ml/data/processed/topics/topics_processed_v2.parquet")
    if not v2_path.is_file():
        pytest.skip("v2 parquet not generated locally")
    df = pd.read_parquet(v2_path)
    assert_zero_lecture_overlap(df)
    assert_zero_cross_split_duplicates(df, similarity_threshold=0.90)
