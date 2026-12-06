"""Public topic-level mastery prediction and its Week 1 fallback."""

from ml_core.knowledge.features import build_features
from ml_core.registry import get_predictor
from ml_core.schemas import Attempt


def predict_mastery(history: list[Attempt], topic_id: int) -> float:
    """Chance (0..1) that the student answers the next question on `topic_id` correctly."""
    return get_predictor("knowledge")(history, topic_id)


def predict_mastery_stub(history: list[Attempt], topic_id: int) -> float:
    """Smoothed correct rate for this student on this topic."""
    return build_features(history, topic_id)["topic_correct_rate"]
