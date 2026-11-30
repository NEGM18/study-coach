"""Issue #55: Run once-only held-out test evaluation comparing Stub vs Model C v1."""

import argparse
import json
import os
import time
from collections import Counter
from pathlib import Path
from typing import Any

import pandas as pd
import yaml
from sklearn.metrics import accuracy_score, f1_score

from ml.topics.scripts.build_dataset import evaluate_topic_predictions
from ml.topics.scripts.train import df_to_chunks, load_topics_from_seed
from ml_core import registry
from ml_core.schemas import Chunk, Topic
from ml_core.topics.clean import assert_zero_cross_split_duplicates, assert_zero_lecture_overlap
from ml_core.topics.predict import load_topics_config


def _load_course_names(seed_path: Path) -> dict[int, str]:
    data = json.loads(seed_path.read_text(encoding="utf-8"))
    return {int(c["course_id"]): str(c["code"]) for c in data.get("courses", [])}


def _evaluate_predictor(
    version: str,
    chunks: list[Chunk],
    topics: list[Topic],
    topics_cfg: dict[str, Any],
) -> tuple[dict[str, Any], list[int]]:
    os.environ["TOPICS_MODEL_VERSION"] = version
    predictor = registry.get_predictor("topics", version=version)
    preds = predictor(chunks, topics, config=topics_cfg)
    y_true = [int(c.topic_id) for c in chunks if c.topic_id is not None]
    y_pred = [p.topic_id for p in preds]
    cids = [c.course_id for c in chunks]
    metrics = evaluate_topic_predictions(y_true, y_pred, course_ids=cids, check_circularity=True)
    return metrics, y_pred


def _collect_top_confusions(
    chunks: list[Chunk],
    y_pred: list[int],
    topics_by_id: dict[int, Topic],
    top_k: int = 10,
) -> list[dict[str, Any]]:
    counts: Counter[tuple[int, int]] = Counter()
    for c, pred_id in zip(chunks, y_pred, strict=True):
        gold_id = int(c.topic_id) if c.topic_id is not None else -1
        if gold_id != pred_id:
            counts[(gold_id, pred_id)] += 1
    out: list[dict[str, Any]] = []
    for (gid, pid), n in counts.most_common(top_k):
        g_name = topics_by_id[gid].name if gid in topics_by_id else str(gid)
        p_name = topics_by_id[pid].name if pid in topics_by_id else str(pid)
        out.append({"gold_id": gid, "gold_name": g_name, "pred_id": pid, "pred_name": p_name, "count": n})
    return out


def _measure_lecture_latency(
    chunks: list[Chunk],
    topics: list[Topic],
    topics_cfg: dict[str, Any],
    n_chunks: int,
) -> float:
    sample = chunks[: min(n_chunks, len(chunks))]
    os.environ["TOPICS_MODEL_VERSION"] = "v1"
    predictor = registry.get_predictor("topics", version="v1")
    # Warm-up once so measurement reflects warm-worker latency on a 40-chunk lecture.
    predictor(sample[:2], topics, config=topics_cfg)
    t0 = time.perf_counter()
    predictor(sample, topics, config=topics_cfg)
    elapsed = time.perf_counter() - t0
    return round(elapsed * (float(n_chunks) / max(1, len(sample))), 4)


def _score_human_verified_os(
    verified_labels_path: Path,
    test_chunks: list[Chunk],
    stub_pred: list[int],
    v1_pred: list[int],
) -> dict[str, Any]:
    verified_raw = json.loads(verified_labels_path.read_text(encoding="utf-8"))
    human_ids = {r["chunk_id"] for r in verified_raw if r.get("label_source") == "human_verified"}
    os_idx = [i for i, c in enumerate(test_chunks) if c.course_id == 2 and c.chunk_id in human_ids]
    os_true = [int(test_chunks[i].topic_id) for i in os_idx if test_chunks[i].topic_id is not None]
    os_stub, os_v1 = [stub_pred[i] for i in os_idx], [v1_pred[i] for i in os_idx]
    return {
        "count": len(os_true),
        "stub_accuracy": round(float(accuracy_score(os_true, os_stub)), 4) if os_true else 0.0,
        "stub_macro_f1": round(float(f1_score(os_true, os_stub, average="macro", zero_division=0.0)), 4)
        if os_true
        else 0.0,
        "v1_accuracy": round(float(accuracy_score(os_true, os_v1)), 4) if os_true else 0.0,
        "v1_macro_f1": round(float(f1_score(os_true, os_v1, average="macro", zero_division=0.0)), 4)
        if os_true
        else 0.0,
    }


def run_evaluation(eval_cfg: dict[str, Any]) -> dict[str, Any]:
    """Verify leakage gates and evaluate Stub vs v1 once on the held-out test split."""
    df = pd.read_parquet(Path(eval_cfg["dataset_path"]))
    assert_zero_lecture_overlap(df)
    assert_zero_cross_split_duplicates(df, similarity_threshold=float(eval_cfg["similarity_threshold"]))

    test_chunks = df_to_chunks(df[df["split"] == str(eval_cfg.get("eval_split", "test"))].copy())
    seed_path = Path(eval_cfg["seed_topics_path"])
    topics, _ = load_topics_from_seed(seed_path, {c.course_id for c in test_chunks})
    topics_by_id = {t.topic_id: t for t in topics}
    topics_cfg = load_topics_config(Path(eval_cfg["topics_config_path"]))

    prev_version = os.environ.get("TOPICS_MODEL_VERSION")
    try:
        stub_metrics, stub_pred = _evaluate_predictor("stub", test_chunks, topics, topics_cfg)
        v1_metrics, v1_pred = _evaluate_predictor("v1", test_chunks, topics, topics_cfg)
        latency_s = _measure_lecture_latency(
            test_chunks, topics, topics_cfg, int(eval_cfg.get("benchmark_chunks_per_lecture", 40))
        )
    finally:
        if prev_version is None:
            os.environ.pop("TOPICS_MODEL_VERSION", None)
        else:
            os.environ["TOPICS_MODEL_VERSION"] = prev_version

    return {
        "test_chunks": len(test_chunks),
        "course_names": _load_course_names(seed_path),
        "stub_overall": stub_metrics,
        "v1_overall": v1_metrics,
        "human_verified_os": _score_human_verified_os(
            Path(eval_cfg["verified_labels_path"]), test_chunks, stub_pred, v1_pred
        ),
        "top_confusions": _collect_top_confusions(
            test_chunks, v1_pred, topics_by_id, int(eval_cfg.get("top_confusion_errors", 10))
        ),
        "latency_40_chunks_s": latency_s,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Evaluate Model C stub vs v1 on held-out test split.")
    parser.add_argument("--config", type=str, default="ml/topics/configs/evaluate.yaml")
    args = parser.parse_args()

    eval_cfg = yaml.safe_load(Path(args.config).read_text(encoding="utf-8"))
    report = run_evaluation(eval_cfg)

    course_names = report.get("course_names", {})
    print("\n" + "=" * 78)
    print(f"HELD-OUT TEST EVALUATION (n={report['test_chunks']} chunks) — STUB vs MODEL C v1")
    print("=" * 78)
    os_r = report["human_verified_os"]
    print(
        f"Headline Human-Verified OS (n={os_r['count']}) : Stub Acc={os_r['stub_accuracy']:.4f}, "
        f"Macro-F1={os_r['stub_macro_f1']:.4f} | "
        f"v1 Acc={os_r['v1_accuracy']:.4f}, Macro-F1={os_r['v1_macro_f1']:.4f}"
    )
    print(
        f"Overall Active Courses (incl. draft)   : Stub Acc={report['stub_overall']['accuracy']:.4f}, "
        f"Macro-F1={report['stub_overall']['macro_f1']:.4f} | "
        f"v1 Acc={report['v1_overall']['accuracy']:.4f}, Macro-F1={report['v1_overall']['macro_f1']:.4f}"
    )
    print("\nPer-Course Breakdown (Stub vs v1):")
    for cid in sorted(report["v1_overall"]["per_course"]):
        s_c = report["stub_overall"]["per_course"][cid]
        v_c = report["v1_overall"]["per_course"][cid]
        cname = course_names.get(cid, str(cid))
        print(
            f"  Course {cid} ({cname}, n={v_c['count']}): "
            f"Stub Acc={s_c['accuracy']:.4f}/F1={s_c['macro_f1']:.4f} -> "
            f"v1 Acc={v_c['accuracy']:.4f}/F1={v_c['macro_f1']:.4f}"
        )
    print(f"\nWarm 40-Chunk Lecture CPU Latency (v1): {report['latency_40_chunks_s']:.4f}s")
    print("\nTop Confusion Errors (v1):")
    for err in report["top_confusions"]:
        print(
            f"  {err['count']}x  Gold: {err['gold_name']} ({err['gold_id']}) "
            f"-> Pred: {err['pred_name']} ({err['pred_id']})"
        )

    eval_out = Path(eval_cfg["model_dir"]) / "test_evaluation.json"
    eval_out.write_text(json.dumps(report, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
