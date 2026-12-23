"""What the worker does for each job type (issue #38). All preprocessing comes from ml_core.

- lecture_slides: extract_file -> topics clean_chunks -> classify_chunks -> lecture_chunks
- lecture_audio: transcribe -> label_segments -> content_segments -> segments_to_chunks -> classify_chunks
  -> lecture_chunks
- quiz_attempt: the student's attempts -> mastery and refreshed study plan

Lecture jobs also store a grounded summary, draft a few quiz questions from the best-tagged chunks
and write a deck of flashcards when GEMINI_API_KEY is set; each drafted answer key must pass the
self-consistency check (answer_check.py). Any of these failing is logged and does not fail the job.
Model versions come from the registry's env vars.
"""

import hashlib
import logging
import os
import tempfile
from collections.abc import Callable
from dataclasses import replace
from pathlib import Path
from typing import Any, Protocol

from ml_core.knowledge.study_plan import StudyPlanSettings, build_study_plan
from ml_core.registry import get_predictor
from ml_core.schemas import (
    Attempt,
    Chunk,
    Flashcard,
    StudyPlanItem,
    SummaryPoint,
    Topic,
    TopicMastery,
    TopicPrediction,
)
from ml_core.speech.chunking import TimedChunk, segments_to_chunks
from ml_core.speech.segment_type import content_segments, label_segments
from ml_core.topics.clean import clean_chunks
from ml_core.topics.extract import extract_file
from ml_core.topics.predict import classify_chunks
from services.worker.answer_check import KeyCheckFailed, answer_check_settings, check_answer_key
from services.worker.flashcard_generator import FlashcardGenerationError, generate_flashcards
from services.worker.gemini import track_usage
from services.worker.lecture_summary import LectureSummaryError, generate_lecture_summary
from services.worker.quiz_generator import QuizGenerationError, generate_quiz_question

LOGGER = logging.getLogger(__name__)
Progress = Callable[[str], None]
WORKER_ONLY_KEYS = ("professor_mapping_path", "cleaning_log", "cleaning_log_path")


class Database(Protocol):
    def lecture(self, lecture_id: int) -> dict: ...
    def set_lecture_status(self, lecture_id: int, status: str) -> None: ...
    def download(self, storage_path: str) -> bytes: ...
    def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None: ...
    def course_topics(self, course_id: int) -> list[Topic]: ...
    def save_lecture_chunks(self, lecture_id: int, rows: list[dict]) -> int: ...
    def save_summary(self, lecture_id: int, points: list[SummaryPoint]) -> None: ...
    def insert_questions(self, rows: list[dict]) -> None: ...
    def save_flashcards(self, lecture_id: int, cards: list[Flashcard]) -> None: ...
    def record_llm_call(self, row: dict) -> None: ...
    def attempts(self, user_id: str) -> list[Attempt]: ...
    def topic_course(self, topic_id: int) -> int: ...
    def course_mastery(self, user_id: str, course_id: int) -> list[TopicMastery]: ...
    def save_mastery_and_plan(
        self, course_id: int, mastery: TopicMastery, previous: list[TopicMastery], plan: list[StudyPlanItem]
    ) -> int: ...


LLM_FEATURE = "lecture_processing"  # groups the worker's Gemini calls in public.student_llm_costs


def _no_progress(stage: str) -> None:
    return None


def process_job(job: dict, db: Database, settings: dict, progress: Progress = _no_progress) -> str:
    """Run one claimed job; returns a one-line summary. Raises on failure.

    `progress(stage)` is called as a lecture moves through reading -> topics -> summary, so the app can show
    the same stages it shows for the Edge Function's own processing.
    """
    if job["job_type"] == "quiz_attempt":
        return update_mastery(job, db, settings["study_plan"])
    if job["job_type"] not in {"lecture_audio", "lecture_slides"}:
        raise ValueError(f"unknown job type {job['job_type']!r}")
    return process_lecture(job, db, settings, progress)


def update_mastery(job: dict, db: Database, settings: StudyPlanSettings) -> str:
    payload = job["payload"]
    user_id, topic_id = str(job["created_by"]), int(payload["topic_id"])
    course_id = (
        int(payload["course_id"]) if payload.get("course_id") is not None else db.topic_course(topic_id)
    )
    previous = db.course_mastery(user_id, course_id)
    history = db.attempts(user_id)
    score = float(get_predictor("knowledge")(history, topic_id))
    updated = TopicMastery(user_id, topic_id, score)
    current = [row for row in previous if row.topic_id != topic_id] + [updated]
    topics = db.course_topics(course_id)
    syllabus = (topic.topic_id for topic in topics if topic.name.strip().casefold() != "other")
    plan = build_study_plan(syllabus, current, user_id=user_id, settings=settings)
    count = db.save_mastery_and_plan(course_id, updated, previous, plan)
    return f"mastery {score:.3f} for topic {topic_id} from {len(history)} attempts, {count} study plan items"


def process_lecture(job: dict, db: Database, settings: dict, progress: Progress = _no_progress) -> str:
    lecture = db.lecture(int(job["lecture_id"]))
    lecture_id, course_id = int(lecture["lecture_id"]), int(lecture["course_id"])
    db.set_lecture_status(lecture_id, "processing")
    topics = db.course_topics(course_id)
    if not topics:
        raise ValueError(f"course {course_id} has no topics to tag chunks with")
    progress("reading")
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / f"upload{Path(lecture['storage_path']).suffix.lower()}"
        data = db.download(lecture["storage_path"])
        remember_hash(lecture, data, db)
        path.write_bytes(data)
        if job["job_type"] == "lecture_audio":
            timed = audio_chunks(path, course_id, lecture_id, settings)
        else:
            timed = [TimedChunk(c, None, None) for c in slide_chunks(path, course_id, lecture_id, settings)]
    if not timed:
        raise ValueError("no lecture text found in the upload")
    progress("topics")
    predictions = classify_chunks([t.chunk for t in timed], topics)
    saved = db.save_lecture_chunks(lecture_id, chunk_rows(timed, predictions))
    # worker_save_lecture_chunks marks the lecture done; keep it processing until the summary and quiz exist,
    # so the app does not ask for a summary that is still being written.
    db.set_lecture_status(lecture_id, "processing")
    progress("summary")
    with track_usage(
        lambda row: db.record_llm_call({**row, "lecture_id": lecture_id, "feature": LLM_FEATURE})
    ):
        summarized = store_summary(timed, db, lecture_id)
        drafted = draft_questions(timed, predictions, settings, db, lecture_id)
        carded = store_flashcards(timed, predictions, settings, db, lecture_id)
    db.set_lecture_status(lecture_id, "done")
    return (
        f"lecture {lecture_id}: {saved} chunks saved, {summarized} summary points, "
        f"{drafted} quiz questions drafted, {carded} flashcards"
    )


def remember_hash(lecture: dict, data: bytes, db: Database) -> None:
    """Save the file's SHA-256 on a lecture stored without one (before migration 0014, or by an older API),
    so a classmate's later upload of the same file shares this lecture instead of processing it again."""
    if lecture.get("content_sha256"):
        return
    try:
        db.set_lecture_hash(int(lecture["lecture_id"]), hashlib.sha256(data).hexdigest())
    except Exception:  # noqa: BLE001 - sharing is an extra; never fail a lecture over it
        LOGGER.warning("lecture %s: could not save its file hash", lecture["lecture_id"], exc_info=True)


def slide_chunks(path: Path, course_id: int, lecture_id: int, settings: dict) -> list[Chunk]:
    """One chunk per slide or page, cleaned with the topics pipeline (names anonymized in memory)."""
    cleaning = {k: v for k, v in settings["topics"].items() if k not in WORKER_ONLY_KEYS}
    raw = [
        Chunk(f"l{lecture_id}_s{page.slide_no:03d}", course_id, lecture_id, page.text, slide_no=page.slide_no)
        for page in extract_file(path, settings=cleaning)
        if page.text.strip()
    ]
    return clean_chunks(raw, cleaning)


def audio_chunks(path: Path, course_id: int, lecture_id: int, settings: dict) -> list[TimedChunk]:
    """Transcribe, keep lecture content (no admin talk, students or fillers), group into chunks."""
    segments = get_predictor("speech")(str(path))
    kept = content_segments(segments, label_segments(segments))
    LOGGER.info("lecture %d: %d of %d segments are lecture content", lecture_id, len(kept), len(segments))
    return segments_to_chunks(kept, course_id, lecture_id, settings["chunking"])


def chunk_rows(timed: list[TimedChunk], predictions: list[TopicPrediction]) -> list[dict[str, Any]]:
    """lecture_chunks rows with each chunk's predicted topic and confidence."""
    by_chunk = {p.chunk_id: p for p in predictions}
    rows = []
    for item in timed:
        chunk, prediction = item.chunk, by_chunk.get(item.chunk.chunk_id)
        rows.append(
            {
                "chunk_id": chunk.chunk_id,
                "course_id": chunk.course_id,
                "text": chunk.text,
                "slide_no": chunk.slide_no,
                "lang": chunk.lang,
                "topic_id": prediction.topic_id if prediction else None,
                "topic_confidence": round(prediction.confidence, 4) if prediction else None,
                "start_s": item.start_s,
                "end_s": item.end_s,
            }
        )
    return rows


def store_summary(timed: list[TimedChunk], db: Database, lecture_id: int) -> int:
    """Save the lecture's cited excerpts; returns the point count (0 when skipped or rejected)."""
    if not os.environ.get("GEMINI_API_KEY", "").strip():
        LOGGER.info("lecture %d: summary skipped (no GEMINI_API_KEY)", lecture_id)
        return 0
    chunks = [replace(t.chunk, lecture_id=lecture_id) for t in timed]
    try:
        summary = generate_lecture_summary(chunks)
    except LectureSummaryError as exc:
        LOGGER.warning("lecture %d: summary skipped: %s", lecture_id, exc)
        return 0
    db.save_summary(lecture_id, summary["points"])
    return len(summary["points"])


def draft_questions(
    timed: list[TimedChunk], predictions: list[TopicPrediction], settings: dict, db: Database, lecture_id: int
) -> int:
    """Quiz drafts from the best chunk of each topic; a draft that errors or fails the check is skipped."""
    wanted = int(settings["questions_per_lecture"])
    if wanted <= 0 or not os.environ.get("GEMINI_API_KEY", "").strip():
        LOGGER.info("lecture %d: quiz drafts skipped (no GEMINI_API_KEY or turned off)", lecture_id)
        return 0
    check = answer_check_settings(settings)
    chunks = {t.chunk.chunk_id: t.chunk for t in timed}
    best: dict[int, TopicPrediction] = {}
    for p in sorted(predictions, key=lambda p: -p.confidence):
        best.setdefault(p.topic_id, p)
    rows = []
    for prediction in best.values():
        if len(rows) >= wanted:
            break
        chunk = chunks[prediction.chunk_id]
        tagged = replace(chunk, lecture_id=lecture_id, topic_id=prediction.topic_id)
        try:
            question = generate_quiz_question(tagged)
            agreement = check_answer_key(question, chunk.text.strip(), check)
        except (QuizGenerationError, KeyCheckFailed, ValueError) as exc:
            LOGGER.warning("lecture %d: quiz draft for %s skipped: %s", lecture_id, chunk.chunk_id, exc)
            continue
        rows.append(
            {
                **question,
                "answer_agreement": agreement,
                "course_id": chunk.course_id,
                "lecture_id": lecture_id,
                "chunk_id": chunk.chunk_id,
            }
        )
    db.insert_questions(rows)
    return len(rows)


def store_flashcards(
    timed: list[TimedChunk], predictions: list[TopicPrediction], settings: dict, db: Database, lecture_id: int
) -> int:
    """Replace the lecture's flashcards; returns the card count (0 when skipped, rejected or not saved)."""
    wanted = int(settings.get("flashcards_per_lecture", 0))
    if wanted <= 0 or not os.environ.get("GEMINI_API_KEY", "").strip():
        LOGGER.info("lecture %d: flashcards skipped (no GEMINI_API_KEY or turned off)", lecture_id)
        return 0
    topic_of = {p.chunk_id: p.topic_id for p in predictions}
    chunks = [
        replace(t.chunk, lecture_id=lecture_id, topic_id=topic_of.get(t.chunk.chunk_id, t.chunk.topic_id))
        for t in timed
    ]
    try:
        cards = generate_flashcards(chunks, max_cards=wanted)
    except FlashcardGenerationError as exc:
        LOGGER.warning("lecture %d: flashcards skipped: %s", lecture_id, exc)
        return 0
    try:
        db.save_flashcards(lecture_id, cards)
    except RuntimeError as exc:  # e.g. BackendError before the flashcards migration is applied
        LOGGER.warning("lecture %d: flashcards not saved: %s", lecture_id, exc)
        return 0
    return len(cards)
