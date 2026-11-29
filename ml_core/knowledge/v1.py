"""Load and score the trusted knowledge v1 bundle trained in issue #42."""

import json
import logging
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
from ml_core.knowledge.predict import predict_mastery_stub
from ml_core.schemas import Attempt

LOGGER = logging.getLogger(__name__)
CONFIG_ENV = "KNOWLEDGE_MODEL_CONFIG"
DEFAULT_CONFIG = "ml/knowledge/configs/predict.yaml"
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

    model_path = config_path.parent / configured_path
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
def _load_bundle(config_path: Path) -> Bundle | None:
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
    ):
        LOGGER.exception("Could not load knowledge v1 from %s; using stub", config_path)
        return None


def predict_mastery(history: list[Attempt], topic_id: int) -> float:
    """Score a trained model for the student's next answer on this topic."""
    if not history:
        return PRIOR_MEAN

    configured = os.environ.get(CONFIG_ENV, "").strip() or DEFAULT_CONFIG
    config_path = Path(configured).absolute()
    with _BUNDLE_LOCK:
        bundle = _load_bundle(config_path)
    if bundle is None:
        return predict_mastery_stub(history, topic_id)

    named_row = pd.DataFrame([build_features(history, topic_id)], columns=bundle.features)
    try:
        probability = float(bundle.model.predict_proba(named_row)[0, 1])
        if not isfinite(probability) or not 0.0 <= probability <= 1.0:
            raise ValueError("Classifier returned an invalid mastery probability")
    except (ArithmeticError, AttributeError, IndexError, RuntimeError, TypeError, ValueError):
        LOGGER.exception("Knowledge v1 scoring failed; using stub")
        return predict_mastery_stub(history, topic_id)
    return probability
