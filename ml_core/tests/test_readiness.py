"""Synthetic acceptance cases for topic-based exam readiness."""

import pytest

from ml_core.knowledge.readiness import calculate_exam_readiness
from ml_core.schemas import TopicMastery

USER_ID = "learner-1"


@pytest.mark.parametrize("topics", [(), (1, 2)], ids=["empty-syllabus", "unassessed-syllabus"])
def test_readiness_without_evidence_is_unknown(topics: tuple[int, ...]) -> None:
    result = calculate_exam_readiness(topics, [], user_id=USER_ID)

    assert result.score is None
    assert result.assessed_topic_count == 0
    assert result.topic_count == len(topics)
    assert result.coverage == 0.0


def test_partial_readiness_averages_only_assessed_topics_and_deduplicates_syllabus() -> None:
    result = calculate_exam_readiness(
        iter([1, 2, 2, 3]),
        iter([TopicMastery(USER_ID, 1, 0.8), TopicMastery(USER_ID, 2, 0.6)]),
        user_id=USER_ID,
    )

    assert result.score == pytest.approx(0.7)
    assert result.assessed_topic_count == 2
    assert result.topic_count == 3
    assert result.coverage == pytest.approx(2 / 3)


def test_weaker_topic_lowers_full_readiness_and_zero_counts_as_assessed() -> None:
    other_topic = TopicMastery(USER_ID, 1, 0.8)
    strong = calculate_exam_readiness([1, 2], [other_topic, TopicMastery(USER_ID, 2, 1.0)], user_id=USER_ID)
    weak = calculate_exam_readiness([1, 2], [other_topic, TopicMastery(USER_ID, 2, 0.0)], user_id=USER_ID)

    assert strong.score == pytest.approx(0.9)
    assert weak.score == pytest.approx(0.4)
    assert weak.assessed_topic_count == weak.topic_count == 2
    assert weak.coverage == 1.0


def test_readiness_excludes_other_students_and_topics_outside_the_exam() -> None:
    mastery = [
        TopicMastery(USER_ID, 1, 0.7),
        TopicMastery("learner-2", 1, 1.0),
        TopicMastery("learner-2", 2, 0.2),
        TopicMastery(USER_ID, 99, 0.0),
    ]

    result = calculate_exam_readiness([1, 2], mastery, user_id=USER_ID)

    assert result.score == pytest.approx(0.7)
    assert result.assessed_topic_count == 1
    assert result.topic_count == 2
    assert result.coverage == 0.5


@pytest.mark.parametrize("mastery", [-0.1, 1.1, float("nan"), float("inf"), -float("inf")])
def test_invalid_in_scope_mastery_raises(mastery: float) -> None:
    with pytest.raises(ValueError, match="mastery"):
        calculate_exam_readiness([1], [TopicMastery(USER_ID, 1, mastery)], user_id=USER_ID)


def test_duplicate_mastery_for_selected_student_and_topic_raises() -> None:
    duplicate = [TopicMastery(USER_ID, 1, 0.7), TopicMastery(USER_ID, 1, 0.8)]

    with pytest.raises(ValueError, match="Duplicate"):
        calculate_exam_readiness([1], duplicate, user_id=USER_ID)
