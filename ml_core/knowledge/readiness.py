"""Summarize a student's mastery across the topics on an exam."""

from collections.abc import Iterable
from dataclasses import dataclass
from statistics import fmean

from ml_core.schemas import TopicMastery


@dataclass(frozen=True)
class ExamReadiness:
    """An assessed-topic score paired with the number of exam topics covered."""

    score: float | None
    assessed_topic_count: int
    topic_count: int

    @property
    def coverage(self) -> float:
        """Fraction of unique exam topics with a recorded mastery score."""
        return self.assessed_topic_count / self.topic_count if self.topic_count else 0.0


def calculate_exam_readiness(
    exam_topic_ids: Iterable[int], topic_mastery: Iterable[TopicMastery], *, user_id: str
) -> ExamReadiness:
    """Average assessed exam topics equally and report coverage separately.

    The score is between 0 and 1 when the student has any mastery records for
    the exam. Pair it with coverage when displaying a partial score. An exam
    without assessed topics has no score.

    Supply current mastery rows with at most one row per student and topic.
    """
    exam_topics = set(exam_topic_ids)
    scores: dict[int, float] = {}
    for row in topic_mastery:
        if row.user_id != user_id or row.topic_id not in exam_topics:
            continue
        if row.topic_id in scores:
            raise ValueError(f"Duplicate topic mastery for topic {row.topic_id}")
        if not 0.0 <= row.mastery <= 1.0:
            raise ValueError(f"Topic {row.topic_id} mastery must be between 0 and 1")
        scores[row.topic_id] = row.mastery

    return ExamReadiness(
        score=fmean(scores.values()) if scores else None,
        assessed_topic_count=len(scores),
        topic_count=len(exam_topics),
    )
