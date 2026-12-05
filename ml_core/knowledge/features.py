"""Topic-agnostic features for model A. Owner: Amr (issue #15).

Built from earlier answers only. Never uses topic or question IDs as inputs:
IDs only select which earlier answers are counted.
"""

import pandas as pd

from ml_core.schemas import Attempt

FEATURES = [
    "prior_correct",
    "prior_wrong",
    "answers_since_last_on_topic",
    "topic_correct_rate",
    "question_correct_rate",
    # v2: the student's overall ability and recent form, plus recent answers on this topic.
    "student_attempts",
    "student_correct_rate",
    "recent5_rate",
    "recent10_rate",
    "recent20_rate",
    "last_on_topic",
    "topic_recent3_rate",
]
PRIOR_MEAN = 0.5  # rate assumed before any evidence
PRIOR_STRENGTH = 2.0  # pseudo-answers behind PRIOR_MEAN
RECENT_WINDOWS = (5, 10, 20)  # last-k answers on any topic -> recent<k>_rate
TOPIC_RECENT_WINDOW = 3  # last-k answers on this topic -> topic_recent3_rate


def smoothed_rate[T: (float, pd.Series)](n_correct: T, n_total: T) -> T:
    """Correct rate pulled toward PRIOR_MEAN when there are few answers."""
    return (n_correct + PRIOR_STRENGTH * PRIOR_MEAN) / (n_total + PRIOR_STRENGTH)


def _recent_rate(answers: list[Attempt], window: int) -> float:
    """Smoothed correct rate over the last `window` answers."""
    recent = answers[-window:]
    return smoothed_rate(float(sum(a.is_correct for a in recent)), float(len(recent)))


def build_features(history: list[Attempt], topic_id: int, question_id: int | None = None) -> dict[str, float]:
    """Features for the student's NEXT answer on `topic_id`, from `history` only."""
    ordered = sorted(history, key=lambda a: a.attempt_order)
    on_topic = [a for a in ordered if a.topic_id == topic_id]
    on_question = [a for a in ordered if question_id is not None and a.question_id == question_id]
    prior_correct = float(sum(a.is_correct for a in on_topic))

    last_index = max((i for i, a in enumerate(ordered) if a.topic_id == topic_id), default=None)
    since_last = float(len(ordered)) if last_index is None else float(len(ordered) - 1 - last_index)

    features = {
        "prior_correct": prior_correct,
        "prior_wrong": float(len(on_topic)) - prior_correct,
        "answers_since_last_on_topic": since_last,
        "topic_correct_rate": smoothed_rate(prior_correct, float(len(on_topic))),
        "question_correct_rate": smoothed_rate(
            float(sum(a.is_correct for a in on_question)), float(len(on_question))
        ),
        "student_attempts": float(len(ordered)),
        "student_correct_rate": _recent_rate(ordered, len(ordered)),
        "last_on_topic": float(on_topic[-1].is_correct) if on_topic else PRIOR_MEAN,
        "topic_recent3_rate": _recent_rate(on_topic, TOPIC_RECENT_WINDOW),
    }
    for window in RECENT_WINDOWS:
        features[f"recent{window}_rate"] = _recent_rate(ordered, window)
    return {name: features[name] for name in FEATURES}


def _windowed_rate(correct: pd.Series, keys: list[pd.Series], window: int | None) -> pd.Series:
    """Smoothed rate over each row's previous `window` rows in its group (None = all of them)."""
    seen = correct.groupby(keys).cumcount().astype(float)
    before = (correct.groupby(keys).cumsum() - correct).astype(float)
    if window is None:
        return smoothed_rate(before, seen)
    dropped = before.groupby(keys).shift(window).fillna(0.0)
    return smoothed_rate(before - dropped, seen.clip(upper=window))


def build_feature_frame(attempts: pd.DataFrame) -> pd.DataFrame:
    """Add FEATURES to app-shaped `quiz_attempts` rows; each row sees only earlier rows.

    Needs columns user_id, topic_id, question_id, attempt_order, is_correct.
    Gives the same numbers as `build_features(earlier_rows, topic_id, question_id)` per row.
    """
    df = attempts.sort_values(["user_id", "attempt_order"]).reset_index(drop=True)
    correct = df["is_correct"].astype(int)
    topic_keys = [df["user_id"], df["topic_id"]]
    question_keys = [df["user_id"], df["question_id"]]

    topic_seen = correct.groupby(topic_keys).cumcount().astype(float)
    df["prior_correct"] = (correct.groupby(topic_keys).cumsum() - correct).astype(float)
    df["prior_wrong"] = topic_seen - df["prior_correct"]
    df["topic_correct_rate"] = smoothed_rate(df["prior_correct"], topic_seen)

    question_seen = correct.groupby(question_keys).cumcount().astype(float)
    question_correct = (correct.groupby(question_keys).cumsum() - correct).astype(float)
    df["question_correct_rate"] = smoothed_rate(question_correct, question_seen)

    position = correct.groupby(df["user_id"]).cumcount().astype(float)
    last_position = position.groupby(topic_keys).shift(1)
    df["answers_since_last_on_topic"] = (position - 1 - last_position).fillna(position)

    student_keys = [df["user_id"]]
    df["student_attempts"] = position
    df["student_correct_rate"] = _windowed_rate(correct, student_keys, None)
    for window in RECENT_WINDOWS:
        df[f"recent{window}_rate"] = _windowed_rate(correct, student_keys, window)
    df["last_on_topic"] = correct.groupby(topic_keys).shift(1).astype(float).fillna(PRIOR_MEAN)
    df["topic_recent3_rate"] = _windowed_rate(correct, topic_keys, TOPIC_RECENT_WINDOW)
    return df
