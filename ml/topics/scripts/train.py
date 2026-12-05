"""Issue #54: Train & benchmark 4 leak-free pairwise topic classifiers on Model C."""

import argparse
import json
import re
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
import yaml
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import GroupKFold, ParameterGrid
from sklearn.neural_network import MLPClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import LinearSVC

from ml_core.schemas import Chunk, Topic
from ml_core.topics.clean import assert_zero_cross_split_duplicates, assert_zero_lecture_overlap
from ml_core.topics.features import TopicPairwiseFeaturizer, extract_keywords_map
from ml_core.topics.predict import load_topics_config, select_predictions_from_pair_scores


def load_topics_from_seed(
    seed_path: Path, allowed_courses: set[int] | None = None
) -> tuple[list[Topic], dict[int, list[Topic]]]:
    """Load syllabus Topic objects filtered to active courses."""
    data = json.loads(seed_path.read_text(encoding="utf-8"))
    raw = data.get("topics", data if isinstance(data, list) else [])
    topics = [
        Topic(
            topic_id=int(t["topic_id"]),
            course_id=int(t["course_id"]),
            name=str(t["name"]),
            description=str(t.get("description", "")),
        )
        for t in raw
        if allowed_courses is None or int(t["course_id"]) in allowed_courses
    ]
    by_course: dict[int, list[Topic]] = {}
    for topic in topics:
        by_course.setdefault(topic.course_id, []).append(topic)
    return topics, by_course


def df_to_chunks(df: pd.DataFrame) -> list[Chunk]:
    """Convert dataset DataFrame rows to Chunk schema dataclasses."""
    return [
        Chunk(
            chunk_id=str(row["chunk_id"]),
            course_id=int(row["course_id"]),
            lecture_id=int(row["lecture_id"]),
            text=str(row["text"]),
            slide_no=int(row["slide_no"]) if pd.notna(row["slide_no"]) else None,
            lang=str(row["lang"]),
            topic_id=int(row["topic_id"]) if pd.notna(row["topic_id"]) else None,
        )
        for _, row in df.iterrows()
    ]


def load_train_val_splits(dataset_path: Path, sim_threshold: float) -> tuple[list[Chunk], list[Chunk]]:
    """Load dataset, verify split leakage invariants, and drop test rows immediately."""
    df = pd.read_parquet(dataset_path)
    assert_zero_lecture_overlap(df)
    assert_zero_cross_split_duplicates(df, similarity_threshold=sim_threshold)

    dev_df = df[df["split"] != "test"].copy()
    del df
    train_df = dev_df[dev_df["split"] == "train"].copy()
    val_df = dev_df[dev_df["split"] == "val"].copy()
    if train_df.empty or val_df.empty:
        raise ValueError(f"Empty split detected: train={len(train_df)}, val={len(val_df)}")
    if not set(train_df["lecture_id"]).isdisjoint(set(val_df["lecture_id"])):
        raise AssertionError("Lecture overlap between train and val splits.")
    return df_to_chunks(train_df), df_to_chunks(val_df)


def build_pairwise_arrays(
    featurizer: TopicPairwiseFeaturizer,
    chunks: list[Chunk],
    topics_by_course: dict[int, list[Topic]],
    fallback_topics: list[Topic],
) -> tuple[np.ndarray, np.ndarray, list[tuple[Chunk, Topic]], np.ndarray, np.ndarray]:
    """Transform chunks into leak-free pairwise features, labels, and lecture groups."""
    x_mat, group_ids, pairs = featurizer.transform_pairs(chunks, topics_by_course, fallback_topics)
    y_pair = np.array([1 if c.topic_id == t.topic_id else 0 for c, t in pairs], dtype=np.int64)
    lec_pair = np.array([c.lecture_id for c, _t in pairs], dtype=np.int64)
    return x_mat, group_ids, pairs, y_pair, lec_pair


def score_predictions(
    chunks: list[Chunk],
    group_ids: np.ndarray,
    pairs: list[tuple[Chunk, Topic]],
    probs: np.ndarray,
    other_threshold: float,
    smoothing_alpha: float = 0.0,
    neighbor_weight: float = 0.70,
    normalize_domain_probs: bool = False,
) -> tuple[float, float, float, float]:
    """Return (acc, macro_f1, human_os_acc, human_os_f1) for pairwise probability scores."""
    preds = select_predictions_from_pair_scores(
        chunks,
        group_ids,
        pairs,
        probs,
        other_threshold,
        smoothing_alpha=smoothing_alpha,
        neighbor_weight=neighbor_weight,
        normalize_domain_probs=normalize_domain_probs,
    )
    y_true = [int(c.topic_id) for c in chunks if c.topic_id is not None]
    y_pred = [p.topic_id for p in preds]
    acc = float(accuracy_score(y_true, y_pred)) if y_true else 0.0
    f1 = float(f1_score(y_true, y_pred, average="macro", zero_division=0.0)) if y_true else 0.0

    os_idx = [i for i, c in enumerate(chunks) if c.course_id == 2]
    os_true = [y_true[i] for i in os_idx]
    os_pred = [y_pred[i] for i in os_idx]
    os_acc = float(accuracy_score(os_true, os_pred)) if os_true else 0.0
    os_f1 = float(f1_score(os_true, os_pred, average="macro", zero_division=0.0)) if os_true else 0.0
    return acc, f1, os_acc, os_f1


def _expand_param_grid(raw_cfg: dict[str, Any]) -> list[dict[str, Any]]:
    grid = {k: (v if isinstance(v, list) else [v]) for k, v in raw_cfg.items()}
    return list(ParameterGrid(grid))


def build_candidate_estimator(
    model_name: str,
    params: dict[str, Any],
    seed: int,
    cv_splits: list[tuple[np.ndarray, np.ndarray]] | int,
) -> Pipeline | CalibratedClassifierCV:
    """Construct Pipeline (with StandardScaler inside CV folds) for a candidate classifier."""
    clean = dict(params)
    if model_name == "random_forest":
        clf = RandomForestClassifier(random_state=seed, n_jobs=-1, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    if model_name == "logistic_regression":
        clf = LogisticRegression(random_state=seed, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    if model_name == "linear_svc_calibrated":
        cal_method = str(clean.pop("calibration_method", "sigmoid"))
        svc = LinearSVC(random_state=seed, **clean)
        inner_pipe = Pipeline([("scaler", StandardScaler()), ("clf", svc)])
        return CalibratedClassifierCV(estimator=inner_pipe, cv=cv_splits, method=cal_method)
    if model_name == "mlp_classifier":
        if "hidden_layer_sizes" in clean and isinstance(clean["hidden_layer_sizes"], list):
            clean["hidden_layer_sizes"] = tuple(clean["hidden_layer_sizes"])
        clf = MLPClassifier(random_state=seed, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    raise ValueError(f"Unsupported model candidate: {model_name}")


def _cv_macro_f1_for_params(
    model_name: str,
    params: dict[str, Any],
    arrays_tr: tuple[np.ndarray, np.ndarray, list[tuple[Chunk, Topic]], np.ndarray, np.ndarray],
    train_chunks: list[Chunk],
    splits: list[tuple[np.ndarray, np.ndarray]],
    seed: int,
    normalize_domain_probs: bool = False,
) -> float:
    x_tr, g_tr, pairs_tr, y_tr, lec_tr = arrays_tr
    fold_scores: list[float] = []
    for tr_idx, va_idx in splits:
        n_inner = max(2, min(3, len(set(lec_tr[tr_idx].tolist()))))
        inner_cv = (
            list(GroupKFold(n_splits=n_inner).split(x_tr[tr_idx], y_tr[tr_idx], lec_tr[tr_idx]))
            if model_name == "linear_svc_calibrated"
            else 3
        )
        est = build_candidate_estimator(model_name, params, seed, cv_splits=inner_cv)
        est.fit(x_tr[tr_idx], y_tr[tr_idx])
        probs = est.predict_proba(x_tr[va_idx])[:, 1]

        orig_g = g_tr[va_idx]
        uniq_c = sorted({int(v) for v in orig_g})
        remap = {orig: idx for idx, orig in enumerate(uniq_c)}
        sub_chunks = [train_chunks[i] for i in uniq_c]
        sub_g = np.array([remap[int(v)] for v in orig_g], dtype=np.int64)
        sub_pairs = [pairs_tr[int(i)] for i in va_idx]
        _, f1, _, _ = score_predictions(
            sub_chunks,
            sub_g,
            sub_pairs,
            probs,
            other_threshold=0.0,
            normalize_domain_probs=normalize_domain_probs,
        )
        fold_scores.append(f1)
    return float(np.mean(fold_scores))


def _tune_val_postprocessing(
    val_chunks: list[Chunk],
    g_va: np.ndarray,
    pairs_va: list[tuple[Chunk, Topic]],
    va_probs: np.ndarray,
    threshold_grid: list[float],
    smoothing_grid: list[float],
    neighbor_weight: float,
    normalize_domain_probs: bool = False,
) -> tuple[float, float, tuple[float, float, float, float]]:
    """Tune (other_threshold, smoothing_alpha) on val; keep alpha=0.0 unless Macro-F1 improves."""
    best_thresh_zero = float(threshold_grid[0])
    best_zero = (-1.0, -1.0, 0.0, 0.0)
    for thr in threshold_grid:
        vacc, vf1, os_vacc, os_vf1 = score_predictions(
            val_chunks,
            g_va,
            pairs_va,
            va_probs,
            float(thr),
            0.0,
            neighbor_weight,
            normalize_domain_probs=normalize_domain_probs,
        )
        if (vf1, vacc) > (best_zero[1], best_zero[0]):
            best_zero = (vacc, vf1, os_vacc, os_vf1)
            best_thresh_zero = float(thr)

    best_thresh, best_alpha, best_tuple = best_thresh_zero, 0.0, best_zero
    for alpha in smoothing_grid:
        if float(alpha) <= 0.0:
            continue
        for thr in threshold_grid:
            vacc, vf1, os_vacc, os_vf1 = score_predictions(
                val_chunks,
                g_va,
                pairs_va,
                va_probs,
                float(thr),
                float(alpha),
                neighbor_weight,
                normalize_domain_probs=normalize_domain_probs,
            )
            if vf1 > best_zero[1] and (vf1, vacc) > (best_tuple[1], best_tuple[0]):
                best_thresh, best_alpha, best_tuple = float(thr), float(alpha), (vacc, vf1, os_vacc, os_vf1)
    return best_thresh, best_alpha, best_tuple


def _measure_candidate_latency(
    featurizer: TopicPairwiseFeaturizer,
    est: Any,
    val_chunks: list[Chunk],
    topics_by_course: dict[int, list[Topic]],
    fallback_topics: list[Topic],
    other_threshold: float,
    smoothing_alpha: float,
    neighbor_weight: float,
    normalize_domain_probs: bool = False,
) -> float:
    sample_chunks = val_chunks[: min(40, len(val_chunks))]
    t0 = time.perf_counter()
    sx, sg, sp = featurizer.transform_pairs(sample_chunks, topics_by_course, fallback_topics)
    sprobs = est.predict_proba(sx)[:, 1]
    select_predictions_from_pair_scores(
        sample_chunks,
        sg,
        sp,
        sprobs,
        other_threshold,
        smoothing_alpha,
        neighbor_weight,
        normalize_domain_probs=normalize_domain_probs,
    )
    return (time.perf_counter() - t0) * (40.0 / max(1, len(sample_chunks)))


def _format_candidate_metrics(
    model_name: str,
    best_params: dict[str, Any],
    best_cv: float,
    best_thresh: float,
    best_alpha: float,
    tr_scores: tuple[float, float],
    val_scores: tuple[float, float, float, float],
    latency_40: float,
) -> dict[str, Any]:
    tr_acc, tr_f1 = tr_scores
    return {
        "model": model_name,
        "best_params": {k: (list(v) if isinstance(v, tuple) else v) for k, v in best_params.items()},
        "cv_macro_f1": round(best_cv, 4),
        "other_threshold": round(best_thresh, 4),
        "smoothing_alpha": round(best_alpha, 4),
        "train_accuracy": round(tr_acc, 4),
        "train_macro_f1": round(tr_f1, 4),
        "val_accuracy": round(val_scores[0], 4),
        "val_macro_f1": round(val_scores[1], 4),
        "os_val_accuracy": round(val_scores[2], 4),
        "os_val_macro_f1": round(val_scores[3], 4),
        "overfitting_gap_f1": round(tr_f1 - val_scores[1], 4),
        "overfitting_gap_acc": round(tr_acc - val_scores[0], 4),
        "latency_40_chunks_s": round(latency_40, 4),
    }


@dataclass(frozen=True)
class _TrainContext:
    featurizer: TopicPairwiseFeaturizer
    arrays_tr: tuple[np.ndarray, np.ndarray, list[tuple[Chunk, Topic]], np.ndarray, np.ndarray]
    arrays_va: tuple[np.ndarray, np.ndarray, list[tuple[Chunk, Topic]], np.ndarray, np.ndarray]
    train_chunks: list[Chunk]
    val_chunks: list[Chunk]
    topics_by_course: dict[int, list[Topic]]
    fallback_topics: list[Topic]
    threshold_grid: list[float]
    smoothing_grid: list[float]
    neighbor_weight: float
    normalize_domain_probs: bool
    group_folds: int
    seed: int


def _benchmark_one_model(
    model_name: str,
    model_cfg: dict[str, Any],
    ctx: _TrainContext,
) -> tuple[dict[str, Any], Any]:
    x_tr, g_tr, pairs_tr, y_tr, lec_tr = ctx.arrays_tr
    x_va, g_va, pairs_va, _, _ = ctx.arrays_va
    n_splits = max(2, min(ctx.group_folds, len(set(lec_tr.tolist()))))
    splits = list(GroupKFold(n_splits=n_splits).split(x_tr, y_tr, lec_tr))
    best_params, best_cv = {}, -1.0
    for cand_params in _expand_param_grid(model_cfg):
        cv_score = _cv_macro_f1_for_params(
            model_name,
            cand_params,
            ctx.arrays_tr,
            ctx.train_chunks,
            splits,
            ctx.seed,
            normalize_domain_probs=ctx.normalize_domain_probs,
        )
        if cv_score > best_cv:
            best_cv, best_params = cv_score, cand_params

    est = build_candidate_estimator(model_name, best_params, ctx.seed, cv_splits=splits)
    est.fit(x_tr, y_tr)
    va_probs, tr_probs = est.predict_proba(x_va)[:, 1], est.predict_proba(x_tr)[:, 1]
    best_thresh, best_alpha, best_val = _tune_val_postprocessing(
        ctx.val_chunks,
        g_va,
        pairs_va,
        va_probs,
        ctx.threshold_grid,
        ctx.smoothing_grid,
        ctx.neighbor_weight,
        normalize_domain_probs=ctx.normalize_domain_probs,
    )
    tr_acc, tr_f1, _, _ = score_predictions(
        ctx.train_chunks,
        g_tr,
        pairs_tr,
        tr_probs,
        best_thresh,
        best_alpha,
        ctx.neighbor_weight,
        normalize_domain_probs=ctx.normalize_domain_probs,
    )
    latency_40 = _measure_candidate_latency(
        ctx.featurizer,
        est,
        ctx.val_chunks,
        ctx.topics_by_course,
        ctx.fallback_topics,
        best_thresh,
        best_alpha,
        ctx.neighbor_weight,
        normalize_domain_probs=ctx.normalize_domain_probs,
    )
    return (
        _format_candidate_metrics(
            model_name, best_params, best_cv, best_thresh, best_alpha, (tr_acc, tr_f1), best_val, latency_40
        ),
        est,
    )


def _update_topics_v1_settings(
    topics_config_path: Path,
    threshold: float,
    smoothing_alpha: float,
    normalize_domain_probs: bool = False,
) -> None:
    """Update v1 settings in topics_config.yaml while preserving comments."""
    if not topics_config_path.is_file():
        return
    text = topics_config_path.read_text(encoding="utf-8")
    p_thr = re.compile(r"(^v1:[ \t]*\r?\n[ \t]*threshold:[ \t]*)([0-9.]+)", re.MULTILINE)
    text, _ = p_thr.subn(rf"\g<1>{threshold:.2f}", text, count=1)
    p_alp = re.compile(
        r"(^v1:[ \t]*\r?\n[ \t]*threshold:[ \t]*[0-9.]+\r?\n[ \t]*smoothing_alpha:[ \t]*)([0-9.]+)",
        re.MULTILINE,
    )
    text, _ = p_alp.subn(rf"\g<1>{smoothing_alpha:.2f}", text, count=1)
    p_norm = re.compile(
        r"(^v1:(?:\r?\n[ \t]+[^\r\n]*)*?\r?\n[ \t]*normalize_domain_probs:[ \t]*)(true|false)",
        re.MULTILINE,
    )
    text, _ = p_norm.subn(rf"\g<1>{str(normalize_domain_probs).lower()}", text, count=1)
    topics_config_path.write_text(text, encoding="utf-8")


def _build_featurizer(
    train_cfg: dict[str, Any], topics_cfg: dict[str, Any], seed: int
) -> TopicPairwiseFeaturizer:
    fcfg = train_cfg.get("features", {})
    return TopicPairwiseFeaturizer(
        svd_components=int(fcfg.get("svd_components", 64)),
        word_ngram_max=int(fcfg.get("word_ngram_max", 2)),
        char_ngram_min=int(fcfg.get("char_ngram_min", 3)),
        char_ngram_max=int(fcfg.get("char_ngram_max", 5)),
        min_df=int(fcfg.get("min_df", 1)),
        use_e5_embeddings=bool(fcfg.get("use_e5_embeddings", False)),
        e5_model_name=str(fcfg.get("e5_model_name", "intfloat/multilingual-e5-small")),
        e5_batch_size=int(fcfg.get("e5_batch_size", 32)),
        seed=seed,
        keywords_map=extract_keywords_map(topics_cfg),
    )


def _save_trained_artifacts(
    train_cfg: dict[str, Any],
    featurizer: TopicPairwiseFeaturizer,
    winner: dict[str, Any],
    estimator: Any,
    results: list[dict[str, Any]],
    counts: tuple[int, int],
    seed: int,
    neighbor_weight: float,
    normalize_domain_probs: bool = False,
) -> dict[str, Any]:
    out_dir = Path(train_cfg["output_dir"])
    out_dir.mkdir(parents=True, exist_ok=True)
    model_path = out_dir / str(train_cfg.get("model_filename", "model.joblib"))
    meta_path = out_dir / str(train_cfg.get("metadata_filename", "metadata.json"))

    bundle: dict[str, Any] = {
        "version": "v1",
        "model_name": winner["model"],
        "featurizer": featurizer,
        "estimator": estimator,
        "other_threshold": winner["other_threshold"],
        "smoothing_alpha": winner["smoothing_alpha"],
        "neighbor_weight": neighbor_weight,
        "normalize_domain_probs": normalize_domain_probs,
        "seed": seed,
    }
    if featurizer.use_e5_embeddings:
        e5_dir = out_dir / "e5_encoder"
        encoder = featurizer._load_e5_encoder()
        if encoder is not None and hasattr(encoder, "save"):
            encoder.save(str(e5_dir))
            bundle["e5_dir"] = "e5_encoder"
    joblib.dump(bundle, model_path, compress=3)

    summary = {
        "version": "v1",
        "seed": seed,
        "train_chunks": counts[0],
        "val_chunks": counts[1],
        "feature_count": len(featurizer.feature_names_),
        "use_e5_embeddings": featurizer.use_e5_embeddings,
        "neighbor_weight": neighbor_weight,
        "normalize_domain_probs": normalize_domain_probs,
        "winner": winner,
        "benchmark": results,
    }
    meta_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary


def train_from_config(train_cfg: dict[str, Any], topics_cfg: dict[str, Any]) -> dict[str, Any]:
    """Execute full leak-free training & 4-model benchmark from loaded configuration dicts."""
    seed = int(train_cfg.get("seed", 42))
    sim_threshold = float(train_cfg.get("similarity_threshold", 0.90))
    max_gap = float(train_cfg.get("max_train_eval_gap", 0.15))

    train_chunks, val_chunks = load_train_val_splits(Path(train_cfg["dataset_path"]), sim_threshold)
    active_courses = {c.course_id for c in train_chunks} | {c.course_id for c in val_chunks}
    topics, topics_by_course = load_topics_from_seed(Path(train_cfg["seed_topics_path"]), active_courses)
    featurizer = _build_featurizer(train_cfg, topics_cfg, seed).fit(train_chunks, topics)

    ctx = _TrainContext(
        featurizer=featurizer,
        arrays_tr=build_pairwise_arrays(featurizer, train_chunks, topics_by_course, topics),
        arrays_va=build_pairwise_arrays(featurizer, val_chunks, topics_by_course, topics),
        train_chunks=train_chunks,
        val_chunks=val_chunks,
        topics_by_course=topics_by_course,
        fallback_topics=topics,
        threshold_grid=[float(t) for t in train_cfg.get("other_threshold_grid", [0.35, 0.50])],
        smoothing_grid=[float(a) for a in train_cfg.get("smoothing_alpha_grid", [0.0])],
        neighbor_weight=float(train_cfg.get("neighbor_weight", 0.70)),
        normalize_domain_probs=bool(train_cfg.get("normalize_domain_probs", False)),
        group_folds=int(train_cfg.get("group_cv_folds", 5)),
        seed=seed,
    )
    results, estimators = [], {}
    for model_name, model_cfg in train_cfg["models"].items():
        metrics, est = _benchmark_one_model(model_name, model_cfg, ctx)
        metrics["overfit_warning"] = metrics["overfitting_gap_f1"] > max_gap
        results.append(metrics)
        estimators[model_name] = est

    winner = min(
        results,
        key=lambda m: (
            bool(m["overfit_warning"]),
            -m["val_macro_f1"],
            -m["val_accuracy"],
            abs(m["overfitting_gap_f1"]),
        ),
    )
    return _save_trained_artifacts(
        train_cfg,
        featurizer,
        winner,
        estimators[winner["model"]],
        results,
        (len(train_chunks), len(val_chunks)),
        seed,
        ctx.neighbor_weight,
        normalize_domain_probs=ctx.normalize_domain_probs,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Train and benchmark 4 Model C classifiers.")
    parser.add_argument("--config", type=str, default="ml/topics/configs/train.yaml")
    args = parser.parse_args()

    train_cfg = yaml.safe_load(Path(args.config).read_text(encoding="utf-8"))
    topics_cfg_path = Path(train_cfg["topics_config_path"])
    topics_cfg = load_topics_config(topics_cfg_path)
    summary = train_from_config(train_cfg, topics_cfg)
    _update_topics_v1_settings(
        topics_cfg_path,
        float(summary["winner"]["other_threshold"]),
        float(summary["winner"]["smoothing_alpha"]),
        normalize_domain_probs=bool(summary.get("normalize_domain_probs", False)),
    )

    print("\n" + "=" * 98)
    print("MODEL C (TOPICS) 4-CLASSIFIER BENCHMARK (LEAK-FREE TRAIN -> VAL)")
    print("=" * 98)
    hdr = (
        f"{'Model':<24} {'TrainAcc':>8} {'TrainF1':>8} {'ValAcc':>8} "
        f"{'ValF1':>8} {'GapF1':>7} {'OS_ValF1':>8} {'Alpha':>6} {'40c(s)':>7}"
    )
    print(hdr)
    for row in summary["benchmark"]:
        flag = " *" if row["model"] == summary["winner"]["model"] else ""
        print(
            f"{row['model']:<24} {row['train_accuracy']:>8.4f} {row['train_macro_f1']:>8.4f} "
            f"{row['val_accuracy']:>8.4f} {row['val_macro_f1']:>8.4f} "
            f"{row['overfitting_gap_f1']:>7.4f} {row['os_val_macro_f1']:>8.4f} "
            f"{row['smoothing_alpha']:>6.2f} {row['latency_40_chunks_s']:>7.4f}{flag}"
        )
    print(
        f"\nWinner (*): {summary['winner']['model']} | "
        f"threshold={summary['winner']['other_threshold']} | "
        f"smoothing_alpha={summary['winner']['smoothing_alpha']}"
    )


if __name__ == "__main__":
    main()
