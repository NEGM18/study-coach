from ml_core.knowledge.study_plan import StudyPlanSettings, build_study_plan
from ml_core.schemas import TopicMastery

SETTINGS: StudyPlanSettings = {
    "target_mastery": 0.75,
    "minutes": {"assess": 10, "practice": 20, "review": 5},
}


def test_study_plan_ranks_gaps_and_uses_only_the_students_topics() -> None:
    plan = build_study_plan(
        [3, 2, 1, 3],
        [
            TopicMastery("student", 1, 0.2),
            TopicMastery("student", 3, 0.9),
            TopicMastery("student", 9, 0.0),
            TopicMastery("peer", 2, 0.95),
        ],
        user_id="student",
        settings=SETTINGS,
    )

    assert [(item.topic_id, item.action, item.minutes) for item in plan] == [
        (1, "practice", 20),
        (2, "assess", 10),
        (3, "review", 5),
    ]
    assert [item.position for item in plan] == [1, 2, 3]
    assert [item.mastery for item in plan] == [0.2, None, 0.9]


def test_study_plan_without_mastery_ranks_initial_assessments_by_topic() -> None:
    plan = build_study_plan([3, 1, 1], [], user_id="student", settings=SETTINGS)

    assert [(item.topic_id, item.action) for item in plan] == [(1, "assess"), (3, "assess")]
    assert build_study_plan([], [], user_id="student", settings=SETTINGS) == []
