"""Model A evaluation: stub vs PFA vs knowledge_model_v1 on the held-out test split.

Scores only `split == "test"` rows of each configured dataset and writes a Markdown report.
Trained versions are scored through `ml_core.knowledge.v1.read_model`, the same loader the worker uses,
and gets the runtime's 0.5 prior on each student's first attempt, so the release gate
compares the predictions the app would really serve.

Run:
    python -m ml.knowledge.scripts.evaluate --config ml/knowledge/configs/evaluate.yaml
"""

import argparse
import logging
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import pandas as pd
import yaml
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, log_loss, roc_auc_score

from ml_core.knowledge.features import PRIOR_MEAN, build_feature_frame
from ml_core.knowledge.v1 import Bundle, read_model

LOGGER = logging.getLogger(__name__)

N_CALIBRATION_BINS = 10
STUB_VERSION = "stub"
PFA_VERSION = "pfa"
TABLE_HEADER = ["| Model | AUC | Accuracy | Log-loss | ECE |", "| --- | ---: | ---: | ---: | ---: |"]


@dataclass(frozen=True)
class DatasetResult:
    """Test-split predictions of every model on one dataset."""

    title: str
    note: str
    y_true: np.ndarray
    n_students: int
    scores: dict[str, np.ndarray]


# ---------------------------------------------------------------------------
# Metrics
# ---------------------------------------------------------------------------


def calibration_table(
    y_true: np.ndarray, y_prob: np.ndarray, n_bins: int = N_CALIBRATION_BINS
) -> pd.DataFrame:
    """Equal-width probability bins with count, mean prediction and observed correct rate.

    Bin i holds predictions in [i/n, (i+1)/n); a prediction of exactly 1.0 goes in the last bin.
    Empty bins are left out.
    """
    y_true = np.asarray(y_true, dtype=float)
    y_prob = np.asarray(y_prob, dtype=float)
    bins = np.minimum((y_prob * n_bins).astype(int), n_bins - 1)
    table = (
        pd.DataFrame({"bin": bins, "y": y_true, "p": y_prob})
        .groupby("bin")
        .agg(count=("y", "size"), mean_pred=("p", "mean"), frac_pos=("y", "mean"))
        .reset_index()
    )
    table["lower"] = table["bin"] / n_bins
    table["upper"] = (table["bin"] + 1) / n_bins
    return table[["bin", "lower", "upper", "count", "mean_pred", "frac_pos"]]


def expected_calibration_error(table: pd.DataFrame) -> float:
    """ECE: each bin's |observed - predicted| gap weighted by its share of predictions."""
    weights = table["count"] / table["count"].sum()
    return float((weights * (table["frac_pos"] - table["mean_pred"]).abs()).sum())


def compute_metrics(y_true: np.ndarray, y_prob: np.ndarray) -> dict[str, float]:
    """AUC, accuracy at 0.5, log-loss and 10-bin count-weighted ECE."""
    y_pred = (np.asarray(y_prob) >= 0.5).astype(int)
    return {
        "auc": float(roc_auc_score(y_true, y_prob)),
        "accuracy": float(accuracy_score(y_true, y_pred)),
        "log_loss": float(log_loss(y_true, y_prob, labels=[0, 1])),
        "ece": expected_calibration_error(calibration_table(y_true, y_prob)),
    }


# ---------------------------------------------------------------------------
# Predictors
# ---------------------------------------------------------------------------


def predict_stub(frame: pd.DataFrame) -> np.ndarray:
    """The stub is the smoothed topic correct rate, already a feature column."""
    return frame["topic_correct_rate"].to_numpy(dtype=np.float64)


def _pfa_matrix(df: pd.DataFrame, skill_columns: list[str] | None = None) -> pd.DataFrame:
    """One-hot skill easiness + per-skill log-count wins and fails (classic PFA)."""
    topic = df["topic_id"].astype(int)
    easiness = pd.get_dummies(topic, prefix="s", dtype=np.float32)
    wins = pd.get_dummies(topic, prefix="c", dtype=np.float32).mul(np.log1p(df["prior_correct"]), axis=0)
    fails = pd.get_dummies(topic, prefix="w", dtype=np.float32).mul(np.log1p(df["prior_wrong"]), axis=0)
    matrix = pd.concat([easiness, wins, fails], axis=1)
    if skill_columns is not None:
        matrix = matrix.reindex(columns=skill_columns, fill_value=0.0)
    return matrix


def train_pfa(train_frame: pd.DataFrame, seed: int) -> tuple[LogisticRegression, list[str]]:
    """Fit PFA on the train split; return the model and the column order it expects."""
    x = _pfa_matrix(train_frame)
    model = LogisticRegression(max_iter=2000, random_state=seed)
    model.fit(x.to_numpy(dtype=np.float32), train_frame["is_correct"].astype(int).to_numpy())
    return model, list(x.columns)


def predict_pfa(model: LogisticRegression, skill_columns: list[str], frame: pd.DataFrame) -> np.ndarray:
    x = _pfa_matrix(frame, skill_columns=skill_columns)
    return model.predict_proba(x.to_numpy(dtype=np.float32))[:, 1]


def predict_trained(frame: pd.DataFrame, bundle: Bundle) -> np.ndarray:
    """Score the bundle on its saved feature order, with the runtime prior on first attempts.

    `predict_mastery()` returns PRIOR_MEAN for an empty history without calling the model,
    so the evaluation does the same for each student's first attempt.
    """
    probs = bundle.model.predict_proba(frame.loc[:, list(bundle.features)])[:, 1]
    return np.where(frame["history_length"].to_numpy() == 0, PRIOR_MEAN, probs)


# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------


def assert_no_leakage(df: pd.DataFrame) -> None:
    """Fail fast if any student appears in more than one split."""
    per_student = df.groupby("user_id")["split"].nunique()
    leakers = per_student[per_student > 1]
    if not leakers.empty:
        raise AssertionError(f"{len(leakers)} student(s) appear in more than one split")
    LOGGER.info("Leakage check passed: every student is in exactly one split")


def build_frames(parquet_path: str) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Return (train, test) feature frames; each row's features use earlier answers only."""
    df = pd.read_parquet(parquet_path)
    assert_no_leakage(df)
    featured = build_feature_frame(df)  # sorted by user_id, attempt_order
    featured["history_length"] = featured.groupby("user_id").cumcount()
    train = featured[featured["split"] == "train"].reset_index(drop=True)
    test = featured[featured["split"] == "test"].reset_index(drop=True)
    LOGGER.info("%s: %d train rows, %d test rows", parquet_path, len(train), len(test))
    return train, test


def evaluate_dataset(
    title: str, note: str, path: str, bundles: dict[str, Bundle], seed: int
) -> DatasetResult:
    """Train PFA on this dataset's train split and score every model on its test split."""
    train, test = build_frames(path)
    pfa, pfa_columns = train_pfa(train, seed)
    scores = {STUB_VERSION: predict_stub(test), PFA_VERSION: predict_pfa(pfa, pfa_columns, test)}
    for version, bundle in bundles.items():
        scores[version] = predict_trained(test, bundle)
    return DatasetResult(
        title=title,
        note=note,
        y_true=test["is_correct"].astype(int).to_numpy(),
        n_students=int(test["user_id"].nunique()),
        scores=scores,
    )


# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------


def metrics_row(name: str, metrics: dict[str, float]) -> str:
    return (
        f"| {name} | {metrics['auc']:.4f} | {metrics['accuracy']:.4f} "
        f"| {metrics['log_loss']:.4f} | {metrics['ece']:.4f} |"
    )


def calibration_lines(name: str, y_true: np.ndarray, y_prob: np.ndarray) -> list[str]:
    lines = [
        f"\n**{name} calibration ({N_CALIBRATION_BINS} bins)**\n",
        "| Bin | Answers | Mean prediction | Observed correct rate |",
        "| --- | ---: | ---: | ---: |",
    ]
    for row in calibration_table(y_true, y_prob).itertuples():
        bounds = f"[{row.lower:.1f}, {row.upper:.1f})"
        lines.append(f"| {bounds} | {row.count:,} | {row.mean_pred:.3f} | {row.frac_pos:.3f} |")
    return lines


def dataset_lines(result: DatasetResult) -> tuple[list[str], dict[str, dict[str, float]]]:
    """Markdown for one dataset plus its metrics by model."""
    metrics = {name: compute_metrics(result.y_true, probs) for name, probs in result.scores.items()}
    lines = [
        f"\n### {result.title}\n",
        f"Test rows: {len(result.y_true):,} | Students: {result.n_students:,}. {result.note}\n",
        *TABLE_HEADER,
        *(metrics_row(name, values) for name, values in metrics.items()),
    ]
    for name in result.scores:
        if name not in (STUB_VERSION, PFA_VERSION):
            lines += calibration_lines(name, result.y_true, result.scores[name])
    return lines, metrics


def gate_lines(metrics: dict[str, dict[str, float]]) -> list[str]:
    """README 5.4: a trained version must beat the stub and the re-measured PFA on held-out ASSISTments."""
    lines = ["\n## Release gate (README 5.4, ASSISTments test AUC)\n"]
    trained = [name for name in metrics if name not in (STUB_VERSION, PFA_VERSION)]
    if not trained:
        return [*lines, "No trained version was scored (`models` is empty).\n"]
    for version in trained:
        auc = metrics[version]["auc"]
        beats = {name: auc > metrics[name]["auc"] for name in (STUB_VERSION, PFA_VERSION)}
        verdict = "PASS" if all(beats.values()) else "FAIL"
        detail = ", ".join(
            f"{'beats' if ok else 'below'} {name} ({metrics[name]['auc']:.4f})" for name, ok in beats.items()
        )
        lines.append(f"- **{version} {verdict}**: AUC {auc:.4f}; {detail}.")
    return [*lines, "\nThe re-measured PFA AUC is the bar.\n"]


METHODOLOGY = [
    "\n## Methodology\n",
    '- Only `split == "test"` rows are scored. Splits are by student; `assert_no_leakage` checks '
    "that no student is in two splits.",
    "- Features come from `build_feature_frame` and use earlier answers only.",
    "- **stub**: smoothed topic correct rate. **pfa**: Performance Factors Analysis (per-skill "
    "easiness plus log-count wins and fails), trained on that dataset's train split.",
    "- **v1 / v2**: `knowledge_model_v<n>`, trained on ASSISTments only, loaded with "
    "`ml_core.knowledge.v1.read_model`. Each student's first attempt gets the runtime prior 0.5.",
    f"- Metrics: ROC AUC, accuracy at 0.5, log-loss, and ECE over {N_CALIBRATION_BINS} equal-width "
    "bins weighted by each bin's share of predictions.",
]


def build_report(results: list[DatasetResult]) -> str:
    lines = [
        "# eval_v1: Model A evaluation report\n",
        "*Generated by `ml/knowledge/scripts/evaluate.py`.*",
        *METHODOLOGY,
    ]
    lines.append("\n## Results\n")
    all_metrics = []
    for result in results:
        section, metrics = dataset_lines(result)
        lines += section
        all_metrics.append(metrics)
    lines += gate_lines(all_metrics[0])
    return "\n".join(lines) + "\n"


def run(config: dict) -> str:
    """Evaluate every configured dataset; the first one decides the release gate."""
    bundles = {version: read_model(Path(path)) for version, path in (config.get("models") or {}).items()}
    results = [
        evaluate_dataset(item["title"], item.get("note", ""), item["path"], bundles, config["seed"])
        for item in config["datasets"]
    ]
    return build_report(results)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("ml/knowledge/configs/evaluate.yaml"))
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    config = yaml.safe_load(args.config.read_text(encoding="utf-8"))
    output = Path(config["output_md"])
    output.write_text(run(config), encoding="utf-8")
    LOGGER.info("Wrote report to %s", output)


if __name__ == "__main__":
    main()
