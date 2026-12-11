"""Public request and response shapes for the study-coach API."""

from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field

from ml_core.schemas import Lang, StudyAction

CourseRole = Literal["student", "admin"]
SourceType = Literal["audio", "slides", "pdf"]
LectureStatus = Literal["pending", "processing", "done", "failed"]
PositiveDbInt = Annotated[int, Field(strict=True, gt=0, le=2_147_483_647)]
NonnegativeDbInt = Annotated[int, Field(strict=True, ge=0, le=2_147_483_647)]
Fraction = Annotated[float, Field(ge=0, le=1)]


class Health(BaseModel):
    status: Literal["ok"]


class Course(BaseModel):
    course_id: int
    code: str
    name: str
    name_ar: str
    description: str


class CourseMembership(BaseModel):
    course_id: int
    role: CourseRole


class Topic(BaseModel):
    topic_id: int
    course_id: int
    name: str
    description: str


class Lecture(BaseModel):
    lecture_id: int
    course_id: int
    title: str
    source_type: SourceType
    status: LectureStatus
    created_at: datetime


class QueuedLecture(BaseModel):
    lecture_id: int
    job_id: int
    status: Literal["pending"]


class LectureChunk(BaseModel):
    chunk_id: str
    course_id: int
    lecture_id: int
    text: str
    slide_no: int | None = None
    lang: Lang = "ar"
    topic_id: int | None = None
    topic_confidence: Fraction | None = None
    start_s: float | None = None
    end_s: float | None = None


class QuizQuestion(BaseModel):
    question_id: int
    topic_id: int
    stem: str
    choices: list[str]


class QuizAttemptRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    question_id: PositiveDbInt
    attempt_order: PositiveDbInt
    selected_index: NonnegativeDbInt
    response_time_ms: PositiveDbInt | None = None
    attempt_count: PositiveDbInt = 1
    hint_count: NonnegativeDbInt = 0


class QuizAttemptResult(BaseModel):
    attempt_id: int
    topic_id: int
    question_id: int
    attempt_order: int
    is_correct: bool
    job_id: int


class Mastery(BaseModel):
    topic_id: int
    mastery: Fraction
    updated_at: datetime


class StudyPlanActivity(BaseModel):
    topic_id: PositiveDbInt
    position: PositiveDbInt
    action: StudyAction
    minutes: PositiveDbInt
    mastery: Fraction | None
    updated_at: datetime


class ExamReadinessResult(BaseModel):
    score: Fraction | None
    coverage: Fraction
    assessed_topic_count: NonnegativeDbInt
    topic_count: PositiveDbInt
