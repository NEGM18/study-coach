"""Load and score the trusted knowledge bundles (v1 from issue #42, v2 from Week 3).

Both versions share this loader and differ only in their YAML config, which names the bundle.
"""

import json
import os
import pickle
from dataclasses import dataclass
from functools import lru_cache
from math import isfinite
from pathlib import Path
from threading import Lock
from typing import Any

import pandas as pd
import yaml

from ml_core.knowledge.features import FEATURES, PRIOR_MEAN, build_features
from ml_core.schemas import Attempt

CONFIG_ENV = "KNOWLEDGE_MODEL_CONFIG"
CONFIG_DIR = Path(__file__).resolve().parents[2] / "ml" / "knowledge" / "configs"
DEFAULT_CONFIG = CONFIG_DIR / "predict.yaml"
DEFAULT_CONFIG_V2 = CONFIG_DIR / "predict_v2.yaml"
# The public topic-level contract has no upcoming question ID.
AVAILABLE_FEATURES = frozenset(FEATURES) - {"question_correct_rate"}
_BUNDLE_LOCK = Lock()


@dataclass(frozen=True)
class Bundle:
    model: Any
    features: tuple[str, ...]


def _read_bundle(config_path: Path) -> Bundle:
    config = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    configured_path = config.get("model_path") if isinstance(config, dict) else None
    if not isinstance(configured_path, str) or not configured_path.strip():
        raise ValueError("The knowledge config must provide model_path")
    return read_model(config_path.parent / configured_path)


def read_model(model_path: Path) -> Bundle:
    """Load `model.pkl` and check it against the `features.json` saved beside it.

    Shared by the runtime and `ml/knowledge/scripts/evaluate.py`, so the release gate scores
    exactly the bundle the worker serves.
    """
    features = json.loads(model_path.with_name("features.json").read_text(encoding="utf-8"))
    if (
        not isinstance(features, list)
        or not features
        or any(not isinstance(name, str) or name not in AVAILABLE_FEATURES for name in features)
        or len(features) != len(set(features))
    ):
        raise ValueError("features.json must list distinct topic-level input columns")
    # Only load the model bundle produced by the project's trusted training pipeline.
    with model_path.open("rb") as model_file:
        model = pickle.load(model_file)
    if (
        not callable(getattr(model, "predict_proba", None))
        or tuple(getattr(model, "feature_names_in_", ())) != tuple(features)
        or tuple(getattr(model, "classes_", ())) != (0, 1)
    ):
        raise ValueError("Saved classifier and its feature manifest do not match")
    return Bundle(model=model, features=tuple(features))


@lru_cache(maxsize=8)
def _load_bundle(config_path: Path) -> Bundle:
    try:
        return _read_bundle(config_path)
    except (
        OSError,
        ValueError,
        EOFError,
        pickle.PickleError,
        ImportError,
        AttributeError,
        TypeError,
        yaml.YAMLError,
    ) as exc:
        raise RuntimeError(f"Could not load knowledge model from {config_path}: {exc}") from exc


def predict_mastery(history: list[Attempt], topic_id: int) -> float:
    """Score knowledge_model_v1 for the student's next answer on this topic."""
    return _score(history, topic_id, DEFAULT_CONFIG)


def predict_mastery_v2(history: list[Attempt], topic_id: int) -> float:
    """Score knowledge_model_v2 for the student's next answer on this topic."""
    return _score(history, topic_id, DEFAULT_CONFIG_V2)


def _score(history: list[Attempt], topic_id: int, default_config: Path) -> float:
    if not history:
        return PRIOR_MEAN

    configured = os.environ.get(CONFIG_ENV, "").strip()
    config_path = Path(configured).absolute() if configured else default_config
    with _BUNDLE_LOCK:
        bundle = _load_bundle(config_path)

    named_row = pd.DataFrame([build_features(history, topic_id)], columns=bundle.features)
    try:
        probability = float(bundle.model.predict_proba(named_row)[0, 1])
        if not isfinite(probability) or not 0.0 <= probability <= 1.0:
            raise ValueError("Classifier returned an invalid mastery probability")
    except (ArithmeticError, AttributeError, IndexError, RuntimeError, TypeError, ValueError) as exc:
        raise RuntimeError(f"Knowledge model scoring failed for topic {topic_id}: {exc}") from exc
    return probability
