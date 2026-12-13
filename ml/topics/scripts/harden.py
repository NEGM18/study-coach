"""Phase 4 hardening audit for Model C (topics): negative control, bias/variance, slices, PSI, serving.

Read-only w.r.t. training: reuses train.py helpers, never refits or overwrites the shipped artifact.
Run from repo root:  python -m ml.topics.scripts.harden [--psi-only]
"""

import argparse
import dataclasses
import hashlib
import json
import random
import statistics
import time
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
import yaml
from sklearn.metrics import accuracy_score, f1_score

from ml.topics.scripts import train as T
from ml_core.topics.ensemble import (
    build_group_slices,
    decode_viterbi_carry_through,
    estimator_pair_logits,
    logits_to_group_probs,
)
from ml_core.topics.predict import classify_chunks_v1, load_topics_config

SEED = 42
BLEND = {"group_softmax": 0.3, "mlp_classifier": 0.48, "logistic_regression": 0.22}


def metrics(y_true: list[int], y_pred: list[int]) -> dict[str, float]:
    return {
        "n": len(y_true),
        "accuracy": round(float(accuracy_score(y_true, y_pred)), 4) if y_true else 0.0,
        "macro_f1": round(float(f1_score(y_true, y_pred, average="macro", zero_division=0.0)), 4)
        if y_true
        else 0.0,
    }


def run_oof(
    chunks: list,
    fold_packs: list[dict],
    weights: dict[str, float],
    cand_cfgs: dict,
    vp: dict,
    train_fracs: tuple[float, ...] = (1.0,),
) -> dict[str, Any]:
    """Fit blended rankers inside each fold. Returns OOF preds (viterbi / unsmoothed / single LR) and gaps."""
    n = len(chunks)
    out = {f: {"vit": [None] * n, "raw": [None] * n, "lr": [None] * n} for f in train_fracs}
    gaps: list[dict] = []
    kw = {
        "switch_penalty": vp["switch_penalty"],
        "other_bias": vp["other_bias"],
        "local_kernel_alpha": vp["local_kernel_alpha"],
        "bookend_other_bonus": vp["bookend_other_bonus"],
        "posterior_temperature": vp["posterior_temperature"],
    }

    def argm(probs, pairs, sl):
        return [pairs[s + int(np.argmax(probs[s:e]))][1].topic_id for s, e in sl]

    for fi, pack in enumerate(fold_packs):
        lecs = sorted({c.lecture_id for c in pack["tr_c"]})
        for frac in train_fracs:
            rng = random.Random(SEED + fi)
            keep = set(rng.sample(lecs, max(1, round(frac * len(lecs))))) if frac < 1 else set(lecs)
            tr_sl = build_group_slices(pack["g_tr"])
            ci_keep = [i for i, c in enumerate(pack["tr_c"]) if c.lecture_id in keep]
            rows = np.concatenate([np.arange(*tr_sl[i]) for i in ci_keep])
            x_tr, y_tr = pack["x_tr"][rows], pack["y_tr"][rows]
            g_tr = np.concatenate([np.full(tr_sl[i][1] - tr_sl[i][0], k) for k, i in enumerate(ci_keep)])
            tr_c = [pack["tr_c"][i] for i in ci_keep]
            pairs_tr = [pack["pairs_tr"][r] for r in rows]
            tr_sl2 = build_group_slices(g_tr)
            va_sl = build_group_slices(pack["g_va"])
            blend_va = np.zeros(len(pack["y_va"]))
            blend_tr = np.zeros(len(y_tr))
            lr_va = None
            for name, w in weights.items():
                est = T.build_candidate_estimator(name, cand_cfgs[name], SEED)
                if name == "group_softmax":
                    est.fit(x_tr, y_tr, g_tr)
                else:
                    est.fit(x_tr, y_tr)
                p_va = logits_to_group_probs(estimator_pair_logits(est, pack["x_va"]), va_sl)
                p_tr = logits_to_group_probs(estimator_pair_logits(est, x_tr), tr_sl2)
                blend_va += w * p_va
                blend_tr += w * p_tr
                if name == "logistic_regression":
                    lr_va = p_va
            vit_va = [
                p.topic_id
                for p in decode_viterbi_carry_through(
                    pack["va_c"], pack["g_va"], pack["pairs_va"], blend_va, **kw
                )
            ]
            vit_tr = [p.topic_id for p in decode_viterbi_carry_through(tr_c, g_tr, pairs_tr, blend_tr, **kw)]
            raw_va = argm(blend_va, pack["pairs_va"], va_sl)
            lr_pred = argm(lr_va, pack["pairs_va"], va_sl)
            for lpos, orig in enumerate(pack["va_idx"]):
                out[frac]["vit"][orig] = vit_va[lpos]
                out[frac]["raw"][orig] = raw_va[lpos]
                out[frac]["lr"][orig] = lr_pred[lpos]
            ytr_true = [c.topic_id for c in tr_c]
            yva_true = [c.topic_id for c in pack["va_c"]]
            gaps.append(
                {
                    "fold": fi,
                    "train_frac": frac,
                    "n_train_chunks": len(tr_c),
                    "train_acc": round(accuracy_score(ytr_true, vit_tr), 4),
                    "train_f1": round(f1_score(ytr_true, vit_tr, average="macro", zero_division=0.0), 4),
                    "val_acc": round(accuracy_score(yva_true, vit_va), 4),
                    "val_f1": round(f1_score(yva_true, vit_va, average="macro", zero_division=0.0), 4),
                }
            )
        print(f"  fold {fi + 1}/{len(fold_packs)} done", flush=True)
    return {"preds": out, "gaps": gaps}


def psi(actual: np.ndarray, entry: dict) -> float:
    edges = np.asarray(entry["edges"], dtype=float)
    exp = np.clip(np.asarray(entry["expected_probs"], dtype=float), 1e-4, None)
    # +5e-7 absorbs the 6-decimal rounding of serialized edges (ties on discrete rank features)
    idx = np.clip(
        np.digitize(np.asarray(actual, dtype=float) + 5e-7, edges[1:-1], right=False), 0, len(exp) - 1
    )
    act = np.clip(np.bincount(idx, minlength=len(exp)) / max(1, len(actual)), 1e-4, None)
    return float(np.sum((act - exp) * np.log(act / exp)))


def stage_cv(cfg, topics_cfg, dev, active, topics, by_course, vp) -> dict[str, Any]:
    report: dict[str, Any] = {}
    n_folds = int(cfg["group_cv_folds"])
    fold_map = T.make_stratified_lecture_folds(dev, n_folds, SEED)
    cand = cfg["caruana_candidates"]
    fractions = (0.25, 0.5, 0.75, 1.0)

    print("[1/4] real-label OOF + learning curve", flush=True)
    packs = T._build_infold_feature_caches(dev, fold_map, n_folds, cfg, topics_cfg, topics, by_course, SEED)
    real = run_oof(dev, packs, BLEND, cand, vp, fractions)
    y = [c.topic_id for c in dev]
    p100 = real["preds"][1.0]
    report["oof_real"] = {
        "upgraded_viterbi": metrics(y, p100["vit"]),
        "blend_unsmoothed": metrics(y, p100["raw"]),
        "honest_baseline_single_logreg": metrics(y, p100["lr"]),
    }

    g100 = [g for g in real["gaps"] if g["train_frac"] == 1.0]
    lc = {}
    for f in fractions:
        gs = [g for g in real["gaps"] if g["train_frac"] == f]
        lc[str(f)] = {
            "train_acc": round(statistics.mean(g["train_acc"] for g in gs), 4),
            "val_acc": round(statistics.mean(g["val_acc"] for g in gs), 4),
            "val_acc_std": round(statistics.pstdev(g["val_acc"] for g in gs), 4),
            "val_f1": round(statistics.mean(g["val_f1"] for g in gs), 4),
        }
    report["bias_variance"] = {
        "per_fold_full_data": g100,
        "learning_curve": lc,
        "mean_train_minus_oof_acc_gap": round(
            statistics.mean(g["train_acc"] - g["val_acc"] for g in g100), 4
        ),
        "fold_val_acc_mean": round(statistics.mean(g["val_acc"] for g in g100), 4),
        "fold_val_acc_std": round(statistics.pstdev(g["val_acc"] for g in g100), 4),
        "val_gain_75_to_100": round(lc["1.0"]["val_acc"] - lc["0.75"]["val_acc"], 4),
    }

    sizes = pd.Series([c.lecture_id for c in dev])
    lec_size = sizes.map(sizes.value_counts()).to_numpy()
    slices: dict[str, dict] = {}

    def add(label: str, idx: list[int]) -> None:
        yt = [y[i] for i in idx]
        slices[label] = {
            "baseline": metrics(yt, [p100["lr"][i] for i in idx]),
            "upgraded": metrics(yt, [p100["vit"][i] for i in idx]),
        }

    for cid in sorted(active):
        add(f"course_{cid}", [i for i, c in enumerate(dev) if c.course_id == cid])
    for lg in sorted({c.lang for c in dev}):
        add(f"lang_{lg}", [i for i, c in enumerate(dev) if c.lang == lg])
    other_ids = {t.topic_id for t in topics if t.name.strip().lower() == "other"}
    add("gold_other", [i for i, c in enumerate(dev) if c.topic_id in other_ids])
    add("gold_non_other", [i for i, c in enumerate(dev) if c.topic_id not in other_ids])
    med = float(np.median(lec_size))
    add("lecture_small(<=median)", [i for i in range(len(dev)) if lec_size[i] <= med])
    add("lecture_large(>median)", [i for i in range(len(dev)) if lec_size[i] > med])
    per_topic = {}
    for tid in sorted(set(y)):
        idx = [i for i, v in enumerate(y) if v == tid]
        per_topic[tid] = {
            "n": len(idx),
            "recall": round(sum(p100["vit"][i] == tid for i in idx) / len(idx), 4),
        }
    report["slices"] = slices
    report["worst_topic_recalls"] = dict(sorted(per_topic.items(), key=lambda kv: kv[1]["recall"])[:8])

    print("[2/4] target-shuffle negative control", flush=True)
    rng = random.Random(SEED)
    sh_labels: dict[int, list[int]] = {}
    for cid in active:
        ids = [c.topic_id for c in dev if c.course_id == cid]
        rng.shuffle(ids)
        sh_labels[cid] = ids
    ptr = dict.fromkeys(active, 0)
    sh_chunks = []
    for c in dev:
        sh_chunks.append(dataclasses.replace(c, topic_id=sh_labels[c.course_id][ptr[c.course_id]]))
        ptr[c.course_id] += 1
    sh_packs = T._build_infold_feature_caches(
        sh_chunks, fold_map, n_folds, cfg, topics_cfg, topics, by_course, SEED
    )
    sh = run_oof(sh_chunks, sh_packs, BLEND, cand, vp)
    ysh = [c.topic_id for c in sh_chunks]
    chance = float(np.mean([1.0 / len(by_course[c.course_id]) for c in dev]))
    maj = {cid: max(set(v), key=v.count) for cid, v in sh_labels.items()}
    maj_acc = float(np.mean([maj[c.course_id] == c.topic_id for c in sh_chunks]))
    shp = sh["preds"][1.0]
    v_sh = metrics(ysh, shp["vit"])
    report["negative_control"] = {
        "shuffled_viterbi": v_sh,
        "shuffled_blend_unsmoothed": metrics(ysh, shp["raw"]),
        "uniform_chance_acc": round(chance, 4),
        "within_course_majority_acc": round(maj_acc, 4),
        "real_viterbi_acc": report["oof_real"]["upgraded_viterbi"]["accuracy"],
        "passed": v_sh["accuracy"] <= max(maj_acc, chance) + 0.08 and v_sh["macro_f1"] <= 0.15,
    }
    return report


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default="ml/topics/configs/train.yaml")
    ap.add_argument("--out", default="ml/topics/hardening_report.json")
    ap.add_argument("--psi-only", action="store_true", help="reuse CV stages from existing report")
    args = ap.parse_args()
    cfg = yaml.safe_load(Path(args.config).read_text(encoding="utf-8"))
    topics_cfg = load_topics_config(Path(cfg["topics_config_path"]))
    out_dir = Path(cfg["output_dir"])
    meta = json.loads((out_dir / "metadata.json").read_text(encoding="utf-8"))
    vp = meta["viterbi_params"]

    model_path = out_dir / cfg.get("model_filename", "model.joblib")
    sha = hashlib.sha256(model_path.read_bytes()).hexdigest()
    if sha != meta["artifact_sha256"]:
        raise SystemExit("Checksum mismatch: refusing to unpickle model.joblib")

    train_chunks, val_chunks = T.load_train_val_splits(
        Path(cfg["dataset_path"]), float(cfg["similarity_threshold"])
    )
    dev = train_chunks + val_chunks
    active = {c.course_id for c in dev}
    topics, by_course = T.load_topics_from_seed(Path(cfg["seed_topics_path"]), active)

    if args.psi_only:
        report = json.loads(Path(args.out).read_text(encoding="utf-8"))
        report.pop("psi", None)
    else:
        report = {"seed": SEED, **stage_cv(cfg, topics_cfg, dev, active, topics, by_course, vp)}
    report["artifact"] = {
        "path": str(model_path.as_posix()),
        "sha256": sha,
        "metadata_sha256": meta["artifact_sha256"],
        "checksum_match": True,
    }

    print("[3/4] serving schema + PSI + latency", flush=True)
    bundle = joblib.load(model_path)  # checksum verified above
    feat = bundle["featurizer"]
    e5_dir = out_dir / bundle.get("e5_dir", "e5_encoder")
    if getattr(feat, "use_e5_embeddings", False) and e5_dir.is_dir():
        feat.e5_model_name = str(e5_dir)
    names = list(feat.feature_names_)
    psi_base = json.loads((out_dir / "psi_baseline.json").read_text(encoding="utf-8"))
    df = pd.read_parquet(cfg["dataset_path"])
    test_c = T.df_to_chunks(df[df["split"] == "test"])  # features only; labels not used here
    x_dev, g_dev, pairs_dev = feat.transform_pairs(dev, by_course, topics)
    x_te, g_te, pairs_te = feat.transform_pairs(test_c, by_course, topics)
    est = bundle["estimator"]

    def post_probs(chunks_, x_, g_, pairs_):
        pr_ = est.predict_group_proba(x_, g_)
        _, post_ = decode_viterbi_carry_through(
            chunks_,
            g_,
            pairs_,
            pr_,
            **vp,
            confidence_calibrator=est.confidence_calibrator,
            return_posteriors=True,
        )
        return post_

    p_dev = post_probs(dev, x_dev, g_dev, pairs_dev)
    p_te = post_probs(test_c, x_te, g_te, pairs_te)

    def psi_table(x, probs):
        res = {
            n: psi(x[:, i], psi_base["features"][n]) for i, n in enumerate(names) if n in psi_base["features"]
        }
        res["predicted_pair_probability"] = psi(
            np.asarray(probs).ravel(), psi_base["features"]["predicted_pair_probability"]
        )
        return res

    report["psi"] = {}
    for label, x, pr in (("self_dev_vs_baseline", x_dev, p_dev), ("test_features_vs_baseline", x_te, p_te)):
        vals = sorted(psi_table(x, pr).items(), key=lambda kv: -kv[1])
        report["psi"][label] = {
            "rows": int(len(x)),
            "max": round(vals[0][1], 4),
            "n_warn(>0.10)": sum(v > 0.10 for _, v in vals),
            "n_alert(>0.25)": sum(v > 0.25 for _, v in vals),
            "top5": {k: round(v, 4) for k, v in vals[:5]},
        }
    report["psi"]["baseline_features_covered"] = len(psi_base["features"])
    report["psi"]["baseline_dev_pair_rows"] = psi_base["dev_pair_rows"]
    report["psi"]["thresholds"] = {"warn": psi_base["warn_threshold"], "alert": psi_base["alert_threshold"]}

    cfgv = load_topics_config()
    sample = val_chunks[:40]
    preds0 = classify_chunks_v1(sample, topics, cfgv)
    preds1 = classify_chunks_v1(sample, topics, cfgv)
    det = [(a.topic_id, round(a.confidence, 6)) for a in preds0] == [
        (a.topic_id, round(a.confidence, 6)) for a in preds1
    ]
    lat = []
    for _ in range(15):
        t0 = time.perf_counter()
        classify_chunks_v1(sample, topics, cfgv)
        lat.append(time.perf_counter() - t0)
    lat.sort()
    report["serving"] = {
        "metadata_feature_count": meta["feature_count"],
        "featurizer_feature_count": len(names),
        "x_dev_width": int(x_dev.shape[1]),
        "psi_baseline_feature_names_match": set(names) <= set(psi_base["features"]),
        "schema_ok": meta["feature_count"] == len(names) == int(x_dev.shape[1]),
        "prediction_fields": [f.name for f in dataclasses.fields(preds0[0])],
        "n_in": len(sample),
        "n_out": len(preds0),
        "deterministic_two_runs": det,
        "e5_encoder_dir_present": e5_dir.is_dir(),
        "latency_40_chunks_s": {
            "p50": round(lat[len(lat) // 2], 3),
            "p95": round(lat[int(len(lat) * 0.95) - 1], 3),
            "max": round(lat[-1], 3),
            "metadata_reported": meta["winner"]["latency_40_chunks_s"],
        },
    }
    Path(args.out).write_text(json.dumps(report, indent=2, default=str), encoding="utf-8")
    print("[4/4] wrote", args.out)


if __name__ == "__main__":
    main()
