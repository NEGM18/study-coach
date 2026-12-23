"""App-shaped row formats shared by training and the app's worker.

Field names match the app's database columns exactly. ml_core/tests/test_schemas.py
checks each row against db/migrations/. Update the row and add a migration in the same
PR when changing its columns.
"""

from dataclasses import dataclass
from datetime import datetime
from typing import Literal, TypedDict

Lang = Literal["ar", "en", "mixed"]
StudyAction = Literal["assess", "practice", "review"]


@dataclass(frozen=True)
class Attempt:
    """One answer to one quiz question. Mirrors the `quiz_attempts` table."""

    user_id: str  # hashed, never a real name or email
    topic_id: int
    question_id: int
    attempt_order: int  # position in this student's history, starting at 1
    is_correct: bool
    response_time_ms: int | None = None
    attempt_count: int = 1
    hint_count: int = 0


@dataclass(frozen=True)
class Segment:
    """One transcribed piece of a lecture recording."""

    start_s: float
    end_s: float
    text: str  # normalized with text_normalize.normalize_for_training
    has_english: bool = False


@dataclass(frozen=True)
class Chunk:
    """One piece of lecture text. Mirrors the `lecture_chunks` table."""

    chunk_id: str
    course_id: int
    lecture_id: int
    text: str
    slide_no: int | None = None
    lang: Lang = "ar"
    topic_id: int | None = None


@dataclass(frozen=True)
class Topic:
    """One syllabus topic. Mirrors the `course_topics` table."""

    topic_id: int
    course_id: int
    name: str
    description: str = ""


@dataclass(frozen=True)
class TopicPrediction:
    chunk_id: str
    topic_id: int
    confidence: float  # 0..1


@dataclass(frozen=True)
class TopicMastery:
    """A student's current mastery of one topic. Mirrors the `topic_mastery` table."""

    user_id: str
    topic_id: int
    mastery: float  # 0..1, from knowledge.predict.predict_mastery
    updated_at: datetime | None = None


class SummaryPoint(TypedDict):
    chunk_id: str
    text: str


@dataclass(frozen=True)
class LectureSummaryRow:
    """A lecture's grounded excerpts. Mirrors `lecture_summaries`."""

    lecture_id: int
    points: list[SummaryPoint]
    updated_at: datetime | None = None


@dataclass(frozen=True)
class Flashcard:
    """One study card generated from a lecture excerpt. Mirrors `flashcards`."""

    course_id: int
    lecture_id: int
    position: int  # 1-based order in the lecture's deck
    front: str
    back: str
    chunk_id: str | None = None  # the excerpt the answer comes from
    topic_id: int | None = None


@dataclass(frozen=True)
class StudyPlanItem:
    """One ordered activity for a student. Mirrors `study_plan_items`."""

    user_id: str
    topic_id: int
    position: int
    action: StudyAction
    minutes: int
    mastery: float | None
    updated_at: datetime | None = None
