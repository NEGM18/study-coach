"""Issue #23, #51, #52, #53: Dataset builder for Model C (Topics Classifier).

Loads verified labels, separates human gold topic_id from stub predictions,
computes honest stub baseline metrics (val/test accuracy, macro-F1, per-course),
splits 70% train / 15% val / 15% grouped strictly by lecture_id (seed 42),
and saves app-shaped parquet dataset to ml/data/processed/topics/topics_processed_v2.parquet.
"""

import argparse
import json
import logging
import random
from pathlib import Path
from typing import Any

import pandas as pd
import yaml
from sklearn.metrics import accuracy_score, f1_score

from ml_core.schemas import Chunk, Topic
from ml_core.topics.clean import assert_zero_cross_split_duplicates, assert_zero_lecture_overlap
from ml_core.topics.predict import classify_chunks

LOGGER = logging.getLogger(__name__)

EXPECTED_COLUMNS = [
    "chunk_id",
    "course_id",
    "lecture_id",
    "text",
    "slide_no",
    "lang",
    "topic_id",
    "split",
]


def load_verified_chunks(
    verified_path: Path,
    allowed_sources: set[str] | None = None,
) -> list[Chunk]:
    """Load labeled chunks. Only allowed_sources get a non-None topic_id."""
    sources = allowed_sources or {"human_verified", "draft_pending_review"}
    with verified_path.open("r", encoding="utf-8") as f:
        data = json.load(f)
    chunks: list[Chunk] = []
    for d in data:
        src = d.get("label_source", "human_verified" if d.get("topic_id") is not None else "pending")
        tid = int(d["topic_id"]) if (d.get("topic_id") is not None and src in sources) else None
        chunks.append(
            Chunk(
                chunk_id=str(d["chunk_id"]),
                course_id=int(d["course_id"]),
                lecture_id=int(d["lecture_id"]),
                text=str(d["text"]),
                slide_no=int(d["slide_no"]) if d.get("slide_no") is not None else None,
                lang=d.get("lang", "ar"),
                topic_id=tid,
            )
        )
    return chunks


def evaluate_topic_predictions(
    y_true: list[int],
    y_pred: list[int],
    course_ids: list[int] | None = None,
    check_circularity: bool = True,
) -> dict[str, Any]:
    """Compute accuracy, macro-F1, and per-course metrics with strict circularity check.

    Fails loudly (raises ValueError) if check_circularity is True and y_true == y_pred on every row.
    """
    if len(y_true) != len(y_pred):
        raise ValueError(f"Length mismatch: {len(y_true)} gold vs {len(y_pred)} pred")
    if not y_true:
        return {"accuracy": 0.0, "macro_f1": 0.0, "per_course": {}}

    if check_circularity and y_true == y_pred:
        raise ValueError(
            "Circular evaluation detected: gold labels and predicted labels are 100% identical on every row!"
        )

    acc = float(accuracy_score(y_true, y_pred))
    macro_f1 = float(f1_score(y_true, y_pred, average="macro", zero_division=0.0))

    per_course: dict[int, dict[str, float | int]] = {}
    if course_ids is not None and len(course_ids) == len(y_true):
        for cid in sorted(set(course_ids)):
            c_indices = [i for i, c in enumerate(course_ids) if c == cid]
            c_true = [y_true[i] for i in c_indices]
            c_pred = [y_pred[i] for i in c_indices]
            c_acc = float(accuracy_score(c_true, c_pred)) if c_true else 0.0
            c_f1 = float(f1_score(c_true, c_pred, average="macro", zero_division=0.0)) if c_true else 0.0
            per_course[cid] = {
                "accuracy": round(c_acc, 4),
                "macro_f1": round(c_f1, 4),
                "count": len(c_indices),
            }

    return {
        "accuracy": round(acc, 4),
        "macro_f1": round(macro_f1, 4),
        "per_course": per_course,
    }


def evaluate_stub_accuracy(
    chunks: list[Chunk],
    topics: list[Topic],
    config: Any = None,
    check_circularity: bool = True,
) -> dict[str, Any]:
    """Compute baseline metrics on labeled chunks only."""
    verified = [c for c in chunks if c.topic_id is not None]
    pending = [c for c in chunks if c.topic_id is None]
    if not verified:
        return {
            "accuracy": 0.0,
            "macro_f1": 0.0,
            "per_course": {},
            "verified_count": 0,
            "pending_count": len(pending),
            "total_count": len(chunks),
        }
    preds = classify_chunks(verified, topics, config=config)
    y_true = [int(c.topic_id) for c in verified if c.topic_id is not None]
    y_pred = [p.topic_id for p in preds]
    course_ids = [c.course_id for c in verified]
    metrics = evaluate_topic_predictions(
        y_true, y_pred, course_ids=course_ids, check_circularity=check_circularity
    )
    metrics["verified_count"] = len(verified)
    metrics["pending_count"] = len(pending)
    metrics["total_count"] = len(chunks)
    return metrics


def split_grouped_by_lecture(
    chunks: list[Chunk],
    seed: int = 42,
    train_ratio: float = 0.70,
    val_ratio: float = 0.15,
) -> dict[int, str]:
    """Deterministically assign each unique lecture_id to train, val, or test."""
    from collections import Counter

    counts = Counter(c.lecture_id for c in chunks)
    total = len(chunks)
    target_train = round(total * train_ratio)
    target_val = round(total * val_ratio)
    target_test = total - target_train - target_val

    by_course: dict[int, set[int]] = {}
    for c in chunks:
        by_course.setdefault(c.course_id, set()).add(c.lecture_id)

    rng = random.Random(seed)
    best_diff = 999999
    best_map: dict[int, str] = {}

    for _ in range(200):
        cur_map: dict[int, str] = {}
        tr_c, val_c, te_c = 0, 0, 0
        for _cid, lecs in sorted(by_course.items()):
            shuffled = sorted(lecs)
            rng.shuffle(shuffled)
            n = len(shuffled)
            nv = max(1, round(n * val_ratio))
            nt = max(1, round(n * (1.0 - train_ratio - val_ratio)))
            ntr = max(1, n - nv - nt)

            for lec_id in shuffled[:ntr]:
                cur_map[lec_id] = "train"
                tr_c += counts[lec_id]
            for lec_id in shuffled[ntr : ntr + nv]:
                cur_map[lec_id] = "val"
                val_c += counts[lec_id]
            for lec_id in shuffled[ntr + nv :]:
                cur_map[lec_id] = "test"
                te_c += counts[lec_id]

        diff = abs(tr_c - target_train) + abs(val_c - target_val) + abs(te_c - target_test)
        if diff < best_diff:
            best_diff = diff
            best_map = cur_map

    return best_map


def build_and_save_dataset(
    chunks: list[Chunk],
    split_map: dict[int, str],
    output_path: Path,
    sim_threshold: float = 0.90,
) -> pd.DataFrame:
    """Build pandas DataFrame matching schemas.py, verify zero leakage, and export as Parquet."""
    rows = [
        {
            "chunk_id": c.chunk_id,
            "course_id": c.course_id,
            "lecture_id": c.lecture_id,
            "text": c.text,
            "slide_no": c.slide_no,
            "lang": c.lang,
            "topic_id": c.topic_id,
            "split": split_map[c.lecture_id],
        }
        for c in chunks
    ]

    df = pd.DataFrame(rows)
    assert list(df.columns) == EXPECTED_COLUMNS, f"Columns mismatch: {df.columns} vs {EXPECTED_COLUMNS}"
    assert_zero_lecture_overlap(df)
    assert_zero_cross_split_duplicates(df, similarity_threshold=sim_threshold)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    df.to_parquet(output_path, index=False, engine="pyarrow")
    return df


def main() -> None:
    parser = argparse.ArgumentParser(description="Build processed Model C topic dataset.")
    parser.add_argument(
        "--config",
        type=str,
        default="ml/topics/configs/topics_config.yaml",
        help="Path to YAML config.",
    )
    parser.add_argument(
        "--output",
        type=str,
        default=None,
        help="Optional override path to output parquet file.",
    )
    parser.add_argument(
        "--annotator1",
        type=str,
        default=None,
        help="Optional path to first annotator JSON export for kappa calculation.",
    )
    parser.add_argument(
        "--annotator2",
        type=str,
        default=None,
        help="Optional path to second annotator JSON export for kappa calculation.",
    )
    args = parser.parse_args()

    with Path(args.config).open("r", encoding="utf-8") as f:
        config = yaml.safe_load(f)

    seed = int(config.get("seed", 42))
    sim_threshold = float(config.get("similarity_threshold", 0.90))
    verified_path = Path(config.get("verified_labels_path", "ml/topics/verified_labels.json"))
    seed_topics_path = Path(config.get("seed_topics_path", "db/seed/course_topics_seed.json"))
    out_parquet = Path(
        args.output
        or config.get("processed_output_path", "ml/data/processed/topics/topics_processed_v2.parquet")
    )

    with seed_topics_path.open("r", encoding="utf-8") as f:
        topics_json = json.load(f)
    raw_topics = topics_json.get("topics", topics_json if isinstance(topics_json, list) else [])
    topics = [
        Topic(
            topic_id=int(t["topic_id"]),
            course_id=int(t["course_id"]),
            name=str(t["name"]),
            description=str(t.get("description", "")),
        )
        for t in raw_topics
    ]

    chunks = load_verified_chunks(verified_path)
    print(f"Loaded {len(chunks)} chunks from {verified_path}.")

    if args.annotator1 and args.annotator2:
        from ml.topics.scripts.compute_kappa import compute_cohen_kappa

        kappa = compute_cohen_kappa(args.annotator1, args.annotator2)
        print(f"Cohen's Kappa Agreement: {kappa:.4f}")

    split_map = split_grouped_by_lecture(chunks, seed=seed)
    df = build_and_save_dataset(chunks, split_map, out_parquet, sim_threshold=sim_threshold)

    print(f"\nSaved processed dataset to {out_parquet} ({len(df)} rows).")
    print("Split counts:\n", df["split"].value_counts())
    print("Course x Split counts:\n", pd.crosstab(df["course_id"], df["split"], margins=True))
    print("Language distribution:\n", df["lang"].value_counts())

    course_names = {1: "ds", 2: "os", 3: "ai", 4: "embedded_systems", 5: "software"}
    print("\n" + "=" * 60)
    print("HONEST CLASSIFIER STUB BASELINE METRICS (Overall Active Courses)")
    print("=" * 60)
    for split_name in ["val", "test"]:
        split_chunks = [c for c in chunks if split_map[c.lecture_id] == split_name]
        metrics = evaluate_stub_accuracy(split_chunks, topics, config=config, check_circularity=True)
        print(
            f"\nSplit '{split_name}' ({metrics['verified_count']} chunks):"
            f"\n  Accuracy : {metrics['accuracy']:.4f}"
            f"\n  Macro-F1 : {metrics['macro_f1']:.4f}"
        )
        for cid, stats in sorted(metrics["per_course"].items()):
            cname = course_names.get(cid, str(cid))
            print(
                f"    Course {cid} ({cname}, n={stats['count']}): "
                f"Acc = {stats['accuracy']:.4f}, Macro-F1 = {stats['macro_f1']:.4f}"
            )

    human_only = load_verified_chunks(verified_path, allowed_sources={"human_verified"})
    os_human_chunks = [c for c in human_only if c.topic_id is not None and c.course_id == 2]
    print("\n" + "=" * 60)
    print("HUMAN-VERIFIED OS ONLY STUB BASELINE METRICS (course_id=2)")
    print("=" * 60)
    for split_name in ["val", "test"]:
        os_split = [c for c in os_human_chunks if split_map[c.lecture_id] == split_name]
        os_metrics = evaluate_stub_accuracy(os_split, topics, config=config, check_circularity=True)
        print(
            f"  Split '{split_name}' (n={os_metrics['verified_count']}): "
            f"Acc = {os_metrics['accuracy']:.4f}, Macro-F1 = {os_metrics['macro_f1']:.4f}"
        )


if __name__ == "__main__":
    main()
