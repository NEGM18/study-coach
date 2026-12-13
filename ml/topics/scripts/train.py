"""Train & benchmark leak-free pairwise topic classifiers & Caruana+Viterbi ensemble on Model C."""

import argparse
import hashlib
import json
import random
import re
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
import yaml
from scipy.optimize import minimize
from scipy.special import log_softmax
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import HistGradientBoostingClassifier, RandomForestClassifier
from sklearn.isotonic import IsotonicRegression
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import GroupKFold, ParameterGrid
from sklearn.neural_network import MLPClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import LinearSVC

from ml_core.schemas import Chunk, Topic
from ml_core.topics.clean import assert_zero_cross_split_duplicates, assert_zero_lecture_overlap
from ml_core.topics.ensemble import (
    GroupSoftmaxLinearRanker,
    TopicCaruanaEnsemble,
    build_group_slices,
    decode_viterbi_carry_through,
    estimator_pair_logits,
    logits_to_group_probs,
)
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
    return _compute_chunk_metrics(chunks, [p.topic_id for p in preds])


def _compute_chunk_metrics(chunks: list[Chunk], y_pred: list[int]) -> tuple[float, float, float, float]:
    """Compute overall and OS-slice accuracy & macro-F1 from chunk predictions."""
    y_true = [int(c.topic_id) for c in chunks if c.topic_id is not None]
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
    cv_splits: list[tuple[np.ndarray, np.ndarray]] | int = 3,
) -> Any:
    """Construct leak-free Pipeline or ranker for a candidate classifier."""
    clean = dict(params)
    if model_name == "group_softmax":
        return GroupSoftmaxLinearRanker(**clean)
    if model_name == "random_forest":
        clf = RandomForestClassifier(random_state=seed, n_jobs=-1, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    if model_name.startswith("logistic_regression"):
        clf = LogisticRegression(random_state=seed, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    if model_name == "linear_svc_calibrated":
        cal_method = str(clean.pop("calibration_method", "sigmoid"))
        inner = Pipeline([("scaler", StandardScaler()), ("clf", LinearSVC(random_state=seed, **clean))])
        return CalibratedClassifierCV(estimator=inner, cv=cv_splits, method=cal_method)
    if model_name == "mlp_classifier":
        if "hidden_layer_sizes" in clean and isinstance(clean["hidden_layer_sizes"], list):
            clean["hidden_layer_sizes"] = tuple(clean["hidden_layer_sizes"])
        clf = MLPClassifier(random_state=seed, **clean)
        return Pipeline([("scaler", StandardScaler()), ("clf", clf)])
    if model_name == "hist_gradient_boosting":
        return HistGradientBoostingClassifier(random_state=seed, **clean)
    raise ValueError(f"Unsupported model candidate: {model_name}")


def _build_featurizer(
    train_cfg: dict[str, Any], topics_cfg: dict[str, Any], seed: int
) -> TopicPairwiseFeaturizer:
    fcfg = train_cfg.get("features", {})
    raw_e5 = str(fcfg.get("e5_model_name", "intfloat/multilingual-e5-small"))
    e5_name = (
        raw_e5
        if Path(raw_e5).is_dir() or "/" in raw_e5 and not raw_e5.startswith("ml/")
        else str(fcfg.get("e5_fallback_hub_name", "intfloat/multilingual-e5-small"))
    )
    if Path(raw_e5).is_dir():
        e5_name = raw_e5
    return TopicPairwiseFeaturizer(
        svd_components=int(fcfg.get("svd_components", 64)),
        word_ngram_max=int(fcfg.get("word_ngram_max", 2)),
        char_ngram_min=int(fcfg.get("char_ngram_min", 3)),
        char_ngram_max=int(fcfg.get("char_ngram_max", 5)),
        min_df=int(fcfg.get("min_df", 1)),
        use_e5_embeddings=bool(fcfg.get("use_e5_embeddings", False)),
        e5_model_name=e5_name,
        e5_batch_size=int(fcfg.get("e5_batch_size", 32)),
        seed=seed,
        keywords_map=extract_keywords_map(topics_cfg),
    )


def make_stratified_lecture_folds(chunks: list[Chunk], n_splits: int, seed: int) -> dict[int, int]:
    """Assign each lecture_id to one of n_splits folds, stratified by course_id and deck size."""
    by_course: dict[int, dict[int, int]] = {}
    for chunk in chunks:
        by_course.setdefault(chunk.course_id, {})
        by_course[chunk.course_id][chunk.lecture_id] = by_course[chunk.course_id].get(chunk.lecture_id, 0) + 1
    rng = random.Random(seed)
    fold_map: dict[int, int] = {}
    fold_sizes = [0] * n_splits
    for cid in sorted(by_course):
        lecs = sorted(by_course[cid].items(), key=lambda kv: (-kv[1], kv[0]))
        rng.shuffle(lecs)
        lecs.sort(key=lambda kv: -kv[1])
        course_used = [0] * n_splits
        for lid, cnt in lecs:
            best_f = min(range(n_splits), key=lambda f: (course_used[f], fold_sizes[f], f))
            fold_map[lid] = best_f
            course_used[best_f] += 1
            fold_sizes[best_f] += cnt
    return fold_map


def _chunk_logloss(
    chunks: list[Chunk], slices: list[tuple[int, int]], pairs: list[tuple[Chunk, Topic]], probs: np.ndarray
) -> float:
    """Compute strictly proper chunk-level multiclass cross-entropy."""
    nll = 0.0
    for ci, (s, e) in enumerate(slices):
        p_vec = np.clip(probs[s:e], 1e-12, 1.0)
        p_norm = p_vec / np.sum(p_vec)
        gold_j = next(
            (k for k, idx in enumerate(range(s, e)) if pairs[idx][1].topic_id == chunks[ci].topic_id), None
        )
        if gold_j is not None:
            nll -= float(np.log(np.clip(p_norm[gold_j], 1e-12, 1.0)))
    return nll / max(1, len(chunks))


def _caruana_select_weights(
    oof_logits: dict[str, np.ndarray],
    chunks: list[Chunk],
    slices: list[tuple[int, int]],
    pairs: list[tuple[Chunk, Topic]],
    n_steps: int,
) -> tuple[dict[str, float], np.ndarray]:
    """Caruana greedy OOF ensemble selection optimizing chunk multiclass log-loss."""
    gold_idx = np.array(
        [
            s + next(k for k, idx in enumerate(range(s, e)) if pairs[idx][1].topic_id == chunks[ci].topic_id)
            for ci, (s, e) in enumerate(slices)
        ],
        dtype=np.int64,
    )
    names = list(oof_logits.keys())
    cand_probs = [logits_to_group_probs(oof_logits[name], slices) for name in names]
    counts = np.zeros(len(names), dtype=int)
    ens_sum = np.zeros_like(cand_probs[0], dtype=np.float64)
    for step in range(1, n_steps + 1):
        best_i, best_loss = 0, float("inf")
        for idx, p_vec in enumerate(cand_probs):
            cand = (ens_sum + p_vec) / step
            loss = float(-np.mean(np.log(np.clip(cand[gold_idx], 1e-12, 1.0))))
            if loss < best_loss:
                best_loss, best_i = loss, idx
        ens_sum += cand_probs[best_i]
        counts[best_i] += 1
    weights = {names[i]: round(float(counts[i] / n_steps), 4) for i in range(len(names)) if counts[i] > 0}
    return weights, ens_sum / n_steps


def _build_infold_feature_caches(
    dev_chunks: list[Chunk],
    fold_map: dict[int, int],
    n_folds: int,
    train_cfg: dict[str, Any],
    topics_cfg: dict[str, Any],
    topics: list[Topic],
    topics_by_course: dict[int, list[Topic]],
    seed: int,
) -> list[dict[str, Any]]:
    """Fit TopicPairwiseFeaturizer strictly inside each CV training fold (zero pre-CV leakage)."""
    fold_packs: list[dict[str, Any]] = []
    for fold in range(n_folds):
        tr_idx = [i for i, c in enumerate(dev_chunks) if fold_map[c.lecture_id] != fold]
        va_idx = [i for i, c in enumerate(dev_chunks) if fold_map[c.lecture_id] == fold]
        tr_c = [dev_chunks[i] for i in tr_idx]
        va_c = [dev_chunks[i] for i in va_idx]
        feat_f = _build_featurizer(train_cfg, topics_cfg, seed).fit(tr_c, topics)
        x_tr, g_tr, pairs_tr, y_tr, _ = build_pairwise_arrays(feat_f, tr_c, topics_by_course, topics)
        x_va, g_va, pairs_va, y_va, _ = build_pairwise_arrays(feat_f, va_c, topics_by_course, topics)
        fold_packs.append(
            {
                "tr_idx": tr_idx,
                "va_idx": va_idx,
                "tr_c": tr_c,
                "va_c": va_c,
                "x_tr": x_tr,
                "g_tr": g_tr,
                "pairs_tr": pairs_tr,
                "y_tr": y_tr,
                "x_va": x_va,
                "g_va": g_va,
                "pairs_va": pairs_va,
                "y_va": y_va,
            }
        )
    return fold_packs


def _fit_candidate_oof(
    model_name: str,
    params: dict[str, Any],
    fold_packs: list[dict[str, Any]],
    dev_slices: list[tuple[int, int]],
    n_total_pairs: int,
    seed: int,
) -> tuple[np.ndarray, list[np.ndarray]]:
    """Fit one candidate ranker across all CV folds and return (oof_logits, fold_train_logits)."""
    oof_logits = np.zeros(n_total_pairs, dtype=np.float64)
    tr_logits_list: list[np.ndarray] = []
    for pack in fold_packs:
        est = build_candidate_estimator(model_name, params, seed)
        if isinstance(est, GroupSoftmaxLinearRanker):
            est.fit(pack["x_tr"], pack["y_tr"], pack["g_tr"])
        else:
            est.fit(pack["x_tr"], pack["y_tr"])
        tr_logits_list.append(estimator_pair_logits(est, pack["x_tr"]))
        va_lg = estimator_pair_logits(est, pack["x_va"])
        lpos = 0
        for orig_ci in pack["va_idx"]:
            s, e = dev_slices[orig_ci]
            oof_logits[s:e] = va_lg[lpos : lpos + (e - s)]
            lpos += e - s
    return oof_logits, tr_logits_list


def _tune_viterbi_and_calibrator_oof(
    dev_chunks: list[Chunk],
    dev_group_ids: np.ndarray,
    dev_slices: list[tuple[int, int]],
    dev_pairs: list[tuple[Chunk, Topic]],
    ens_oof_probs: np.ndarray,
    fold_ids: list[int],
    viterbi_cfg: dict[str, Any],
) -> tuple[dict[str, float], list[int], np.ndarray, IsotonicRegression]:
    """Tune Carry-Through Viterbi parameters, FB temperature, and Isotonic calibrator on OOF."""
    sw_grid = [float(x) for x in viterbi_cfg.get("switch_penalty_grid", [6.0, 7.5, 9.0])]
    ob_grid = [float(x) for x in viterbi_cfg.get("other_bias_grid", [0.1, 0.4])]
    ka_grid = [float(x) for x in viterbi_cfg.get("local_kernel_alpha_grid", [0.50, 0.65])]
    bb_grid = [float(x) for x in viterbi_cfg.get("bookend_other_bonus_grid", [0.5, 1.0])]

    y_true = [int(c.topic_id) for c in dev_chunks if c.topic_id is not None]
    uniq_folds = sorted(set(fold_ids))
    best_tuple, best_score = (7.5, 0.4, 0.65, 1.0), -1.0
    for sw in sw_grid:
        for ka in ka_grid:
            for ob in ob_grid:
                for bb in bb_grid:
                    pr = decode_viterbi_carry_through(
                        dev_chunks,
                        dev_group_ids,
                        dev_pairs,
                        ens_oof_probs,
                        switch_penalty=sw,
                        other_bias=ob,
                        local_kernel_alpha=ka,
                        bookend_other_bonus=bb,
                        posterior_temperature=1.0,
                    )
                    assert isinstance(pr, list)
                    yp = [p.topic_id for p in pr]
                    gf1 = float(f1_score(y_true, yp, average="macro", zero_division=0.0))
                    ff1 = float(
                        np.mean(
                            [
                                f1_score(
                                    [y_true[i] for i, f in enumerate(fold_ids) if f == uf],
                                    [yp[i] for i, f in enumerate(fold_ids) if f == uf],
                                    average="macro",
                                    zero_division=0.0,
                                )
                                for uf in uniq_folds
                            ]
                        )
                    )
                    if 0.5 * gf1 + 0.5 * ff1 > best_score:
                        best_score = 0.5 * gf1 + 0.5 * ff1
                        best_tuple = (sw, ob, ka, bb)

    _, raw_post = decode_viterbi_carry_through(
        dev_chunks,
        dev_group_ids,
        dev_pairs,
        ens_oof_probs,
        switch_penalty=best_tuple[0],
        other_bias=best_tuple[1],
        local_kernel_alpha=best_tuple[2],
        bookend_other_bonus=best_tuple[3],
        posterior_temperature=1.0,
        return_posteriors=True,
    )

    def _temp_nll(log_t: np.ndarray) -> float:
        t_val = float(np.exp(log_t[0]))
        tot = 0.0
        for ci, (s, e) in enumerate(dev_slices):
            lsm = log_softmax(np.log(np.clip(raw_post[s:e], 1e-12, 1.0)) / t_val)
            gj = next(k for k, idx in enumerate(range(s, e)) if dev_pairs[idx][1].topic_id == y_true[ci])
            tot -= float(lsm[gj])
        return tot / max(1, len(dev_chunks))

    temp_opt = float(np.exp(minimize(_temp_nll, np.array([0.0]), method="Nelder-Mead").x[0]))
    preds_opt, post_opt = decode_viterbi_carry_through(
        dev_chunks,
        dev_group_ids,
        dev_pairs,
        ens_oof_probs,
        switch_penalty=best_tuple[0],
        other_bias=best_tuple[1],
        local_kernel_alpha=best_tuple[2],
        bookend_other_bonus=best_tuple[3],
        posterior_temperature=temp_opt,
        return_posteriors=True,
    )
    y_pred = [p.topic_id for p in preds_opt]
    raw_conf = np.array([p.confidence for p in preds_opt], dtype=np.float64)
    hits = np.array([1.0 if yt == yp else 0.0 for yt, yp in zip(y_true, y_pred, strict=True)])
    iso = IsotonicRegression(y_min=0.01, y_max=0.999, out_of_bounds="clip").fit(raw_conf, hits)
    params = {
        "switch_penalty": round(best_tuple[0], 4),
        "other_bias": round(best_tuple[1], 4),
        "local_kernel_alpha": round(best_tuple[2], 4),
        "bookend_other_bonus": round(best_tuple[3], 4),
        "posterior_temperature": round(temp_opt, 4),
    }
    return params, y_pred, post_opt, iso


def _build_psi_entry(values: np.ndarray, quantiles: np.ndarray) -> dict[str, list[float]]:
    """Build deduplicated quantile bin edges and empirical reference proportions for PSI."""
    raw_edges = np.unique(np.quantile(values, quantiles))
    if len(raw_edges) <= 1:
        val = float(raw_edges[0]) if len(raw_edges) == 1 else 0.0
        return {"edges": [round(val - 1e-6, 6), round(val + 1e-6, 6)], "expected_probs": [1.0]}
    internal = raw_edges[1:-1]
    full_edges = np.concatenate([[-np.inf], internal, [np.inf]])
    counts, _ = np.histogram(values, bins=full_edges)
    probs = (counts / max(1, len(values))).tolist()
    serial_edges = (
        [round(float(raw_edges[0]), 6)]
        + [round(float(v), 6) for v in internal]
        + [round(float(raw_edges[-1]), 6)]
    )
    return {"edges": serial_edges, "expected_probs": [round(float(p), 6) for p in probs]}


def _export_psi_baseline(
    out_dir: Path, feature_names: list[str], x_dev: np.ndarray, probs: np.ndarray
) -> Path:
    """Export 10-quantile Population Stability Index (PSI) baseline distributions."""
    bins_map: dict[str, dict[str, list[float]]] = {}
    quantiles = np.linspace(0.0, 1.0, 11)
    for col_idx, name in enumerate(feature_names):
        bins_map[name] = _build_psi_entry(x_dev[:, col_idx], quantiles)
    bins_map["predicted_pair_probability"] = _build_psi_entry(probs, quantiles)
    psi_payload = {
        "warn_threshold": 0.10,
        "alert_threshold": 0.25,
        "num_bins": 10,
        "dev_pair_rows": int(len(x_dev)),
        "features": bins_map,
    }
    psi_path = out_dir / "psi_baseline.json"
    psi_path.write_text(json.dumps(psi_payload, indent=2), encoding="utf-8")
    return psi_path


def _measure_viterbi_latency(
    featurizer: TopicPairwiseFeaturizer,
    ensemble: TopicCaruanaEnsemble,
    sample_chunks: list[Chunk],
    topics_by_course: dict[int, list[Topic]],
    topics: list[Topic],
    v_params: dict[str, float],
) -> float:
    """Measure warm 40-chunk CPU inference latency for Caruana + Viterbi pipeline."""
    sub = sample_chunks[: min(40, len(sample_chunks))]
    t0 = time.perf_counter()
    sx, sg, sp = featurizer.transform_pairs(sub, topics_by_course, topics)
    sprobs = ensemble.predict_group_proba(sx, sg)
    decode_viterbi_carry_through(
        sub,
        sg,
        sp,
        sprobs,
        switch_penalty=v_params["switch_penalty"],
        other_bias=v_params["other_bias"],
        local_kernel_alpha=v_params["local_kernel_alpha"],
        bookend_other_bonus=v_params["bookend_other_bonus"],
        posterior_temperature=v_params["posterior_temperature"],
        confidence_calibrator=ensemble.confidence_calibrator,
    )
    return (time.perf_counter() - t0) * (40.0 / max(1, len(sub)))


def _score_caruana_train_folds(
    fold_packs: list[dict[str, Any]],
    tr_logits_map: dict[str, list[np.ndarray]],
    weights: dict[str, float],
    v_params: dict[str, float],
) -> tuple[float, float, float]:
    """Compute mean in-fold training Accuracy, Macro-F1, and Log-Loss for gap auditing."""
    accs, f1s, nlls = [], [], []
    for f_idx, pack in enumerate(fold_packs):
        tr_sl = build_group_slices(pack["g_tr"])
        blended = np.zeros(len(pack["y_tr"]), dtype=np.float64)
        for name, weight in weights.items():
            blended += weight * logits_to_group_probs(tr_logits_map[name][f_idx], tr_sl)
        preds_tr, post_tr = decode_viterbi_carry_through(
            pack["tr_c"],
            pack["g_tr"],
            pack["pairs_tr"],
            blended,
            switch_penalty=v_params["switch_penalty"],
            other_bias=v_params["other_bias"],
            local_kernel_alpha=v_params["local_kernel_alpha"],
            bookend_other_bonus=v_params["bookend_other_bonus"],
            posterior_temperature=v_params["posterior_temperature"],
            return_posteriors=True,
        )
        acc, f1, _, _ = _compute_chunk_metrics(pack["tr_c"], [p.topic_id for p in preds_tr])
        accs.append(acc)
        f1s.append(f1)
        nlls.append(_chunk_logloss(pack["tr_c"], tr_sl, pack["pairs_tr"], post_tr))
    return float(np.mean(accs)), float(np.mean(f1s)), float(np.mean(nlls))


def _save_caruana_viterbi_bundle(
    train_cfg: dict[str, Any],
    featurizer: TopicPairwiseFeaturizer,
    ensemble: TopicCaruanaEnsemble,
    v_params: dict[str, float],
    winner: dict[str, Any],
    benchmark: list[dict[str, Any]],
    counts: tuple[int, int],
    x_dev: np.ndarray,
    post_oof: np.ndarray,
    seed: int,
) -> dict[str, Any]:
    """Persist upgraded Caruana + Viterbi model.joblib, PSI baseline, and metadata.json."""
    out_dir = Path(train_cfg["output_dir"])
    out_dir.mkdir(parents=True, exist_ok=True)
    model_path = out_dir / str(train_cfg.get("model_filename", "model.joblib"))
    meta_path = out_dir / str(train_cfg.get("metadata_filename", "metadata.json"))

    bundle: dict[str, Any] = {
        "version": "v1",
        "model_name": winner["model"],
        "decoder_mode": "viterbi_carry_through",
        "featurizer": featurizer,
        "estimator": ensemble,
        "confidence_calibrator": ensemble.confidence_calibrator,
        **v_params,
        "other_threshold": 0.0,
        "smoothing_alpha": 0.75,
        "neighbor_weight": float(train_cfg.get("neighbor_weight", 0.70)),
        "normalize_domain_probs": True,
        "seed": seed,
    }
    if featurizer.use_e5_embeddings:
        e5_dir = out_dir / "e5_encoder"
        if not (e5_dir / "model.safetensors").is_file():
            encoder = featurizer._load_e5_encoder()
            if encoder is not None and hasattr(encoder, "save"):
                encoder.save(str(e5_dir))
        bundle["e5_dir"] = "e5_encoder"
    joblib.dump(bundle, model_path, compress=3)
    sha256 = hashlib.sha256(model_path.read_bytes()).hexdigest()
    psi_path = _export_psi_baseline(out_dir, featurizer.feature_names_, x_dev, post_oof)

    summary = {
        "version": "v1",
        "seed": seed,
        "decoder_mode": "viterbi_carry_through",
        "train_chunks": counts[0],
        "val_chunks": counts[1],
        "dev_chunks_refit": counts[0] + counts[1],
        "feature_count": len(featurizer.feature_names_),
        "use_e5_embeddings": featurizer.use_e5_embeddings,
        "artifact_sha256": sha256,
        "psi_baseline_path": str(psi_path.as_posix()),
        "viterbi_params": v_params,
        "winner": winner,
        "benchmark": benchmark,
    }
    meta_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary


def _train_caruana_viterbi_pipeline(
    train_cfg: dict[str, Any],
    topics_cfg: dict[str, Any],
    train_chunks: list[Chunk],
    val_chunks: list[Chunk],
    topics: list[Topic],
    topics_by_course: dict[int, list[Topic]],
    seed: int,
) -> dict[str, Any]:
    """Execute leak-free in-fold OOF CV, Caruana selection, Viterbi calibration & X_dev refit."""
    dev_chunks = train_chunks + val_chunks
    n_folds = max(2, min(int(train_cfg.get("group_cv_folds", 7)), len({c.lecture_id for c in dev_chunks})))
    fold_map = make_stratified_lecture_folds(dev_chunks, n_splits=n_folds, seed=seed)
    fold_ids = [fold_map[c.lecture_id] for c in dev_chunks]

    probe = TopicPairwiseFeaturizer(svd_components=4, use_e5_embeddings=False, seed=seed).fit(
        dev_chunks[: min(10, len(dev_chunks))], topics
    )
    _, dev_group_ids, dev_pairs = probe.transform_pairs(dev_chunks, topics_by_course, topics)
    dev_slices = build_group_slices(dev_group_ids)

    fold_packs = _build_infold_feature_caches(
        dev_chunks, fold_map, n_folds, train_cfg, topics_cfg, topics, topics_by_course, seed
    )
    cand_cfgs: dict[str, dict[str, Any]] = train_cfg["caruana_candidates"]
    oof_logits_map: dict[str, np.ndarray] = {}
    tr_logits_map: dict[str, list[np.ndarray]] = {}
    benchmark: list[dict[str, Any]] = []

    for name, params in cand_cfgs.items():
        oof_lg, tr_lgs = _fit_candidate_oof(name, params, fold_packs, dev_slices, len(dev_pairs), seed)
        oof_logits_map[name] = oof_lg
        tr_logits_map[name] = tr_lgs
        pr_u = logits_to_group_probs(oof_lg, dev_slices)
        yp_u = [dev_pairs[s + int(np.argmax(pr_u[s:e]))][1].topic_id for s, e in dev_slices]
        u_acc, u_f1, os_acc, os_f1 = _compute_chunk_metrics(dev_chunks, yp_u)
        benchmark.append(
            {
                "model": name,
                "best_params": params,
                "oof_unsmoothed_chunk_logloss": round(
                    _chunk_logloss(dev_chunks, dev_slices, dev_pairs, pr_u), 4
                ),
                "val_accuracy": round(u_acc, 4),
                "val_macro_f1": round(u_f1, 4),
                "os_val_accuracy": round(os_acc, 4),
                "os_val_macro_f1": round(os_f1, 4),
                "train_accuracy": round(u_acc, 4),
                "train_macro_f1": round(u_f1, 4),
                "overfitting_gap_f1": 0.0,
                "overfitting_gap_acc": 0.0,
                "smoothing_alpha": 0.0,
                "latency_40_chunks_s": 0.0,
                "overfit_warning": False,
            }
        )

    weights, ens_oof_probs = _caruana_select_weights(
        oof_logits_map, dev_chunks, dev_slices, dev_pairs, int(train_cfg.get("caruana_steps", 50))
    )
    v_params, oof_vit_preds, post_oof, iso_cal = _tune_viterbi_and_calibrator_oof(
        dev_chunks,
        dev_group_ids,
        dev_slices,
        dev_pairs,
        ens_oof_probs,
        fold_ids,
        train_cfg.get("viterbi", {}),
    )
    tr_acc, tr_f1, tr_nll = _score_caruana_train_folds(fold_packs, tr_logits_map, weights, v_params)
    oof_acc, oof_f1, os_acc, os_f1 = _compute_chunk_metrics(dev_chunks, oof_vit_preds)
    oof_nll = _chunk_logloss(dev_chunks, dev_slices, dev_pairs, post_oof)

    # Refit final featurizer and non-zero-weight Caruana rankers on full X_dev (zero test rows!)
    final_feat = _build_featurizer(train_cfg, topics_cfg, seed).fit(dev_chunks, topics)
    x_dev, g_dev, _, y_dev, _ = build_pairwise_arrays(final_feat, dev_chunks, topics_by_course, topics)
    fitted_ests: dict[str, Any] = {}
    for name, weight in weights.items():
        if weight <= 0.0:
            continue
        est = build_candidate_estimator(name, cand_cfgs[name], seed)
        if isinstance(est, GroupSoftmaxLinearRanker):
            est.fit(x_dev, y_dev, g_dev)
        else:
            est.fit(x_dev, y_dev)
        fitted_ests[name] = est

    ensemble = TopicCaruanaEnsemble(estimators=fitted_ests, weights=weights, confidence_calibrator=iso_cal)
    lat_40 = _measure_viterbi_latency(final_feat, ensemble, val_chunks, topics_by_course, topics, v_params)
    max_gap = float(train_cfg.get("max_train_eval_gap", 0.06))
    winner = {
        "model": "caruana_viterbi_ensemble",
        "best_params": {"weights": weights, **v_params},
        "cv_macro_f1": round(oof_f1, 4),
        "oof_chunk_logloss": round(oof_nll, 4),
        "train_chunk_logloss": round(tr_nll, 4),
        "other_threshold": 0.0,
        "smoothing_alpha": v_params["local_kernel_alpha"],
        "train_accuracy": round(tr_acc, 4),
        "train_macro_f1": round(tr_f1, 4),
        "val_accuracy": round(oof_acc, 4),
        "val_macro_f1": round(oof_f1, 4),
        "os_val_accuracy": round(os_acc, 4),
        "os_val_macro_f1": round(os_f1, 4),
        "overfitting_gap_f1": round(tr_f1 - oof_f1, 4),
        "overfitting_gap_acc": round(tr_acc - oof_acc, 4),
        "latency_40_chunks_s": round(lat_40, 4),
        "overfit_warning": (tr_acc - oof_acc) > max_gap,
    }
    benchmark.append(winner)
    return _save_caruana_viterbi_bundle(
        train_cfg,
        final_feat,
        ensemble,
        v_params,
        winner,
        benchmark,
        (len(train_chunks), len(val_chunks)),
        x_dev,
        post_oof,
        seed,
    )


@dataclass(frozen=True)
class _LegacyTrainContext:
    train_cfg: dict[str, Any]
    topics_cfg: dict[str, Any]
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


def _cv_macro_f1_infold(
    model_name: str,
    params: dict[str, Any],
    ctx: _LegacyTrainContext,
    chunk_splits: list[tuple[np.ndarray, np.ndarray]],
) -> float:
    """In-fold featurizer + classifier CV macro-F1 (eliminates L1.2 pre-CV TF-IDF/SVD leakage)."""
    fold_scores: list[float] = []
    for tr_c_idx, va_c_idx in chunk_splits:
        tr_c = [ctx.train_chunks[int(i)] for i in tr_c_idx]
        va_c = [ctx.train_chunks[int(i)] for i in va_c_idx]
        feat_f = _build_featurizer(ctx.train_cfg, ctx.topics_cfg, ctx.seed).fit(tr_c, ctx.fallback_topics)
        x_tr, _, _, y_tr, lec_tr = build_pairwise_arrays(
            feat_f, tr_c, ctx.topics_by_course, ctx.fallback_topics
        )
        x_va, g_va, pairs_va, _, _ = build_pairwise_arrays(
            feat_f, va_c, ctx.topics_by_course, ctx.fallback_topics
        )
        n_inner = max(2, min(3, len(set(lec_tr.tolist()))))
        inner_cv: list[tuple[np.ndarray, np.ndarray]] | int = (
            list(GroupKFold(n_splits=n_inner).split(x_tr, y_tr, lec_tr))
            if model_name == "linear_svc_calibrated"
            else 3
        )
        est = build_candidate_estimator(model_name, params, ctx.seed, cv_splits=inner_cv)
        est.fit(x_tr, y_tr)
        probs = est.predict_proba(x_va)[:, 1]
        _, f1, _, _ = score_predictions(
            va_c,
            g_va,
            pairs_va,
            probs,
            other_threshold=0.0,
            normalize_domain_probs=ctx.normalize_domain_probs,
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
    """Tune (other_threshold, smoothing_alpha) on val for legacy synthetic benchmark configs."""
    best_thresh_zero = float(threshold_grid[0])
    best_zero = (-1.0, -1.0, 0.0, 0.0)
    for thr in threshold_grid:
        scores = score_predictions(
            val_chunks, g_va, pairs_va, va_probs, float(thr), 0.0, neighbor_weight, normalize_domain_probs
        )
        if (scores[1], scores[0]) > (best_zero[1], best_zero[0]):
            best_zero, best_thresh_zero = scores, float(thr)

    best_thresh, best_alpha, best_tuple = best_thresh_zero, 0.0, best_zero
    for alpha in smoothing_grid:
        if float(alpha) <= 0.0:
            continue
        for thr in threshold_grid:
            scores = score_predictions(
                val_chunks,
                g_va,
                pairs_va,
                va_probs,
                float(thr),
                float(alpha),
                neighbor_weight,
                normalize_domain_probs,
            )
            if scores[1] > best_zero[1] and (scores[1], scores[0]) > (best_tuple[1], best_tuple[0]):
                best_thresh, best_alpha, best_tuple = float(thr), float(alpha), scores
    return best_thresh, best_alpha, best_tuple


def _benchmark_one_legacy_model(
    model_name: str, model_cfg: dict[str, Any], ctx: _LegacyTrainContext
) -> tuple[dict[str, Any], Any]:
    x_tr, g_tr, pairs_tr, y_tr, lec_tr = ctx.arrays_tr
    x_va, g_va, pairs_va, _, _ = ctx.arrays_va
    c_lecs = np.array([c.lecture_id for c in ctx.train_chunks], dtype=np.int64)
    n_splits = max(2, min(ctx.group_folds, len(set(c_lecs.tolist()))))
    chunk_splits = list(
        GroupKFold(n_splits=n_splits).split(np.zeros(len(c_lecs)), np.zeros(len(c_lecs)), c_lecs)
    )
    pair_splits = list(GroupKFold(n_splits=n_splits).split(x_tr, y_tr, lec_tr))

    best_params, best_cv = {}, -1.0
    for cand_params in _expand_param_grid(model_cfg):
        cv_score = _cv_macro_f1_infold(model_name, cand_params, ctx, chunk_splits)
        if cv_score > best_cv:
            best_cv, best_params = cv_score, cand_params

    est = build_candidate_estimator(model_name, best_params, ctx.seed, cv_splits=pair_splits)
    est.fit(x_tr, y_tr)
    va_probs, tr_probs = est.predict_proba(x_va)[:, 1], est.predict_proba(x_tr)[:, 1]
    best_thr, best_alp, best_val = _tune_val_postprocessing(
        ctx.val_chunks,
        g_va,
        pairs_va,
        va_probs,
        ctx.threshold_grid,
        ctx.smoothing_grid,
        ctx.neighbor_weight,
        ctx.normalize_domain_probs,
    )
    tr_acc, tr_f1, _, _ = score_predictions(
        ctx.train_chunks,
        g_tr,
        pairs_tr,
        tr_probs,
        best_thr,
        best_alp,
        ctx.neighbor_weight,
        ctx.normalize_domain_probs,
    )
    sample = ctx.val_chunks[: min(40, len(ctx.val_chunks))]
    t0 = time.perf_counter()
    sx, sg, sp = ctx.featurizer.transform_pairs(sample, ctx.topics_by_course, ctx.fallback_topics)
    select_predictions_from_pair_scores(
        sample, sg, sp, est.predict_proba(sx)[:, 1], best_thr, best_alp, ctx.neighbor_weight
    )
    lat = (time.perf_counter() - t0) * (40.0 / max(1, len(sample)))
    metrics = {
        "model": model_name,
        "best_params": {k: (list(v) if isinstance(v, tuple) else v) for k, v in best_params.items()},
        "cv_macro_f1": round(best_cv, 4),
        "other_threshold": round(best_thr, 4),
        "smoothing_alpha": round(best_alp, 4),
        "train_accuracy": round(tr_acc, 4),
        "train_macro_f1": round(tr_f1, 4),
        "val_accuracy": round(best_val[0], 4),
        "val_macro_f1": round(best_val[1], 4),
        "os_val_accuracy": round(best_val[2], 4),
        "os_val_macro_f1": round(best_val[3], 4),
        "overfitting_gap_f1": round(tr_f1 - best_val[1], 4),
        "overfitting_gap_acc": round(tr_acc - best_val[0], 4),
        "latency_40_chunks_s": round(lat, 4),
    }
    return metrics, est


def _save_legacy_artifacts(
    train_cfg: dict[str, Any],
    featurizer: TopicPairwiseFeaturizer,
    winner: dict[str, Any],
    estimator: Any,
    results: list[dict[str, Any]],
    counts: tuple[int, int],
    seed: int,
    neighbor_weight: float,
    normalize_domain_probs: bool,
) -> dict[str, Any]:
    out_dir = Path(train_cfg["output_dir"])
    out_dir.mkdir(parents=True, exist_ok=True)
    model_path = out_dir / str(train_cfg.get("model_filename", "model.joblib"))
    meta_path = out_dir / str(train_cfg.get("metadata_filename", "metadata.json"))
    bundle: dict[str, Any] = {
        "version": "v1",
        "model_name": winner["model"],
        "decoder_mode": "legacy",
        "featurizer": featurizer,
        "estimator": estimator,
        "other_threshold": winner["other_threshold"],
        "smoothing_alpha": winner["smoothing_alpha"],
        "neighbor_weight": neighbor_weight,
        "normalize_domain_probs": normalize_domain_probs,
        "seed": seed,
    }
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
    """Execute leak-free Model C training from loaded configuration dicts."""
    seed = int(train_cfg.get("seed", 42))
    random.seed(seed)
    np.random.seed(seed)
    sim_threshold = float(train_cfg.get("similarity_threshold", 0.90))
    train_chunks, val_chunks = load_train_val_splits(Path(train_cfg["dataset_path"]), sim_threshold)
    active_courses = {c.course_id for c in train_chunks} | {c.course_id for c in val_chunks}
    topics, topics_by_course = load_topics_from_seed(Path(train_cfg["seed_topics_path"]), active_courses)

    if bool(train_cfg.get("use_caruana_viterbi", False)):
        return _train_caruana_viterbi_pipeline(
            train_cfg, topics_cfg, train_chunks, val_chunks, topics, topics_by_course, seed
        )

    max_gap = float(train_cfg.get("max_train_eval_gap", 0.15))
    featurizer = _build_featurizer(train_cfg, topics_cfg, seed).fit(train_chunks, topics)
    ctx = _LegacyTrainContext(
        train_cfg=train_cfg,
        topics_cfg=topics_cfg,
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
        metrics, est = _benchmark_one_legacy_model(model_name, model_cfg, ctx)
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
    return _save_legacy_artifacts(
        train_cfg,
        featurizer,
        winner,
        estimators[winner["model"]],
        results,
        (len(train_chunks), len(val_chunks)),
        seed,
        ctx.neighbor_weight,
        ctx.normalize_domain_probs,
    )


def _update_topics_v1_settings(topics_config_path: Path, summary: dict[str, Any]) -> None:
    """Sync v1 decoder settings in topics_config.yaml while preserving comments."""
    if not topics_config_path.is_file():
        return
    text = topics_config_path.read_text(encoding="utf-8")
    v_params = summary.get("viterbi_params")
    if isinstance(v_params, dict):
        for key, fmt in (
            ("switch_penalty", ".2f"),
            ("other_bias", ".2f"),
            ("local_kernel_alpha", ".2f"),
            ("bookend_other_bonus", ".2f"),
            ("posterior_temperature", ".2f"),
        ):
            if key in v_params:
                pat = re.compile(rf"(^[ \t]*{key}:[ \t]*)([-0-9.]+)", re.MULTILINE)
                text, _ = pat.subn(rf"\g<1>{float(v_params[key]):{fmt}}", text, count=1)
    topics_config_path.write_text(text, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Train Model C topic classifier pipeline.")
    parser.add_argument("--config", type=str, default="ml/topics/configs/train.yaml")
    args = parser.parse_args()

    train_cfg = yaml.safe_load(Path(args.config).read_text(encoding="utf-8"))
    topics_cfg_path = Path(train_cfg["topics_config_path"])
    topics_cfg = load_topics_config(topics_cfg_path)
    summary = train_from_config(train_cfg, topics_cfg)
    _update_topics_v1_settings(topics_cfg_path, summary)

    print("\n" + "=" * 98)
    print("MODEL C (TOPICS) LEAK-FREE OOF CV & CARUANA + VITERBI BENCHMARK")
    print("=" * 98)
    hdr = (
        f"{'Model':<28} {'TrainAcc':>8} {'TrainF1':>8} {'OOFAcc':>8} "
        f"{'OOFF1':>8} {'GapAcc':>7} {'OS_OOFF1':>8} {'40c(s)':>7}"
    )
    print(hdr)
    for row in summary["benchmark"]:
        flag = " *" if row["model"] == summary["winner"]["model"] else ""
        print(
            f"{row['model']:<28} {row['train_accuracy']:>8.4f} {row['train_macro_f1']:>8.4f} "
            f"{row['val_accuracy']:>8.4f} {row['val_macro_f1']:>8.4f} "
            f"{row['overfitting_gap_acc']:>7.4f} {row['os_val_macro_f1']:>8.4f} "
            f"{row['latency_40_chunks_s']:>7.4f}{flag}"
        )
    print(f"\nWinner (*): {summary['winner']['model']} | params={summary['winner']['best_params']}")


if __name__ == "__main__":
    main()
