"""Order study activities by current mastery and course readiness."""

from collections.abc import Iterable
from typing import TypedDict

from ml_core.knowledge.readiness import calculate_exam_readiness
from ml_core.schemas import StudyAction, StudyPlanItem, TopicMastery


class StudyPlanSettings(TypedDict):
    target_mastery: float
    minutes: dict[StudyAction, int]


def build_study_plan(
    topic_ids: Iterable[int],
    topic_mastery: Iterable[TopicMastery],
    *,
    user_id: str,
    settings: StudyPlanSettings,
) -> list[StudyPlanItem]:
    """Prioritize weaker topics and assess topics without a mastery record."""
    topics = set(topic_ids)
    assessed = [row for row in topic_mastery if row.user_id == user_id and row.topic_id in topics]
    readiness = calculate_exam_readiness(topics, assessed, user_id=user_id)
    scores = {row.topic_id: row.mastery for row in assessed}
    # Low coverage discounts the readiness estimate used to rank unassessed topics.
    unassessed = (readiness.score or 0.0) * readiness.coverage
    ordered = sorted(topics, key=lambda topic: (scores.get(topic, unassessed), topic in scores, topic))

    plan = []
    for position, topic_id in enumerate(ordered, start=1):
        score = scores.get(topic_id)
        action: StudyAction
        if score is None:
            action = "assess"
        elif score < settings["target_mastery"]:
            action = "practice"
        else:
            action = "review"
        plan.append(StudyPlanItem(user_id, topic_id, position, action, settings["minutes"][action], score))
    return plan
