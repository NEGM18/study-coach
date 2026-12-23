"""Worker (issue #38): jobs end done or failed with rows written; a failing job does not stop the worker."""

from pathlib import Path
from urllib.parse import parse_qs, urlsplit

import pytest

from ml_core.schemas import Attempt, Flashcard, Segment, StudyPlanItem, Topic, TopicMastery, TopicPrediction
from ml_core.speech.chunking import segments_to_chunks, text_lang
from ml_core.topics.extract import Page
from services.worker import main, pipelines
from services.worker.db import WorkerDB

SETTINGS = {
    "poll_seconds": 0,
    "max_tries": 2,
    "error_chars": 40,
    "questions_per_lecture": 2,
    "flashcards_per_lecture": 3,
    "topics": {"min_words": 3, "professor_mapping_path": "never/read.json"},
    "chunking": {"max_words": 6, "max_seconds": 90},
    "study_plan": {"target_mastery": 0.75, "minutes": {"assess": 10, "practice": 20, "review": 5}},
}
TOPICS = [Topic(1, 7, "Scheduling"), Topic(2, 7, "Memory")]


class FakeDB:
    def __init__(self, jobs: list[dict]) -> None:
        self.jobs = jobs
        self.finished: list[tuple[int, str, str | None]] = []
        self.lecture_status: list[tuple[int, str]] = []
        self.chunks: dict[int, list[dict]] = {}
        self.questions: list[dict] = []
        self.summaries: dict[int, list[dict]] = {}
        self.flashcards: dict[int, list[Flashcard]] = {}
        self.llm_calls: list[dict] = []
        self.mastery: dict[tuple[str, int], float] = {}
        self.plans: dict[tuple[str, int], list[StudyPlanItem]] = {}
        self.history = [Attempt("u1", 1, 5, i, i % 2 == 0) for i in range(1, 5)]
        self.hashes: dict[int, str] = {}

    def claim_job(self) -> dict | None:
        return self.jobs.pop(0) if self.jobs else None

    def finish_job(self, job_id: int, status: str, error: str | None = None) -> None:
        self.finished.append((job_id, status, error))

    def lecture(self, lecture_id: int) -> dict:
        kind = "audio" if lecture_id == 20 else "slides"
        return {
            "lecture_id": lecture_id,
            "course_id": 7,
            "source_type": kind,
            "storage_path": f"7/{lecture_id}.pdf",
        }

    def set_lecture_status(self, lecture_id: int, status: str) -> None:
        self.lecture_status.append((lecture_id, status))

    def download(self, storage_path: str) -> bytes:
        return b"%PDF fake"

    def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None:
        self.hashes[lecture_id] = content_sha256

    def course_topics(self, course_id: int) -> list[Topic]:
        return TOPICS

    def save_lecture_chunks(self, lecture_id: int, rows: list[dict]) -> int:
        self.chunks[lecture_id] = rows
        return len(rows)

    def save_summary(self, lecture_id: int, points: list[dict]) -> None:
        self.summaries[lecture_id] = points

    def insert_questions(self, rows: list[dict]) -> None:
        self.questions += rows

    def save_flashcards(self, lecture_id: int, cards: list[Flashcard]) -> None:
        self.flashcards[lecture_id] = cards

    def record_llm_call(self, row: dict) -> None:
        self.llm_calls.append(row)

    def attempts(self, user_id: str) -> list[Attempt]:
        return [row for row in self.history if row.user_id == user_id]

    def topic_course(self, topic_id: int) -> int:
        return next(topic.course_id for topic in TOPICS if topic.topic_id == topic_id)

    def course_mastery(self, user_id: str, course_id: int) -> list[TopicMastery]:
        return [
            TopicMastery(owner, topic_id, score)
            for (owner, topic_id), score in self.mastery.items()
            if owner == user_id and self.topic_course(topic_id) == course_id
        ]

    def save_mastery_and_plan(
        self, course_id: int, mastery: TopicMastery, previous: list[TopicMastery], plan: list[StudyPlanItem]
    ) -> int:
        assert previous == self.course_mastery(mastery.user_id, course_id)
        self.mastery[(mastery.user_id, mastery.topic_id)] = mastery.mastery
        self.plans[(mastery.user_id, course_id)] = plan
        return len(plan)


def fake_classify(chunks: list, topics: list[Topic]) -> list[TopicPrediction]:
    return [TopicPrediction(c.chunk_id, topics[i % 2].topic_id, 0.9 - i / 10) for i, c in enumerate(chunks)]


@pytest.fixture(autouse=True)
def offline(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    for var in ("KNOWLEDGE_MODEL_VERSION", "SPEECH_MODEL_VERSION", "TOPICS_MODEL_VERSION"):
        monkeypatch.delenv(var, raising=False)
    monkeypatch.setattr(pipelines, "classify_chunks", fake_classify)
    pages = [
        Page(1, "Process scheduling with round robin and time quantum", False, False),
        Page(2, "Virtual memory uses page tables and the TLB cache", False, False),
        Page(3, "   ", False, True),
    ]
    monkeypatch.setattr(pipelines, "extract_file", lambda path, settings: pages)


def test_slide_job_writes_tagged_chunks_and_ends_done() -> None:
    db = FakeDB([{"job_id": 1, "job_type": "lecture_slides", "lecture_id": 10, "tries": 1}])
    assert main.run_once(db, SETTINGS) is True
    assert db.finished == [(1, "done", None)]
    rows = db.chunks[10]
    assert [r["chunk_id"] for r in rows] == ["l10_s001", "l10_s002"]
    assert [r["topic_id"] for r in rows] == [1, 2]
    assert rows[0]["slide_no"] == 1 and rows[0]["start_s"] is None
    # worker_save_lecture_chunks marks it done; the worker keeps it processing until summary and quiz exist.
    assert db.lecture_status == [(10, "processing"), (10, "processing"), (10, "done")]
    assert db.questions == []  # no GEMINI_API_KEY: no drafts
    assert db.summaries == {}  # and no summary


def test_audio_job_keeps_content_segments_in_timed_chunks(monkeypatch: pytest.MonkeyPatch) -> None:
    segments = [
        Segment(0.0, 4.0, "النهارده هنتكلم عن ال scheduler"),
        Segment(4.0, 8.0, "ال round robin بيدي كل process وقت"),
        Segment(8.0, 9.0, ""),
    ]
    real = pipelines.get_predictor
    monkeypatch.setattr(
        pipelines,
        "get_predictor",
        lambda model: (lambda path: segments) if model == "speech" else real(model),
    )
    db = FakeDB([{"job_id": 2, "job_type": "lecture_audio", "lecture_id": 20, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(2, "done", None)]
    rows = db.chunks[20]
    assert [(r["start_s"], r["end_s"], r["lang"]) for r in rows] == [(0.0, 4.0, "mixed"), (4.0, 8.0, "mixed")]


def test_quiz_attempt_jobs_update_mastery_and_refresh_study_plan() -> None:
    db = FakeDB(
        [
            {
                "job_id": 3,
                "job_type": "quiz_attempt",
                "created_by": "u1",
                "payload": {"topic_id": 1},
                "tries": 1,
            }
        ]
    )
    main.run_once(db, SETTINGS)
    assert db.finished == [(3, "done", None)]
    first_score = db.mastery[("u1", 1)]
    first_plan = db.plans[("u1", 7)]
    assert {item.topic_id: item.action for item in first_plan} == {1: "practice", 2: "assess"}

    db.history.extend(Attempt("u1", 1, 5, i, True) for i in range(5, 25))
    db.jobs.append(
        {
            "job_id": 4,
            "job_type": "quiz_attempt",
            "created_by": "u1",
            "payload": {"topic_id": 1, "course_id": 7},
            "tries": 1,
        }
    )
    main.run_once(db, SETTINGS)

    assert db.finished[-1] == (4, "done", None)
    assert db.mastery[("u1", 1)] > first_score
    assert {item.topic_id: item.action for item in db.plans[("u1", 7)]} == {1: "review", 2: "assess"}


def test_worker_reads_quiz_history_past_the_first_page(monkeypatch: pytest.MonkeyPatch) -> None:
    db = WorkerDB("https://example.supabase.co", "test-worker-key", "lectures")
    calls = []
    pages = iter([[1, 2], [4], []])

    def page(method: str, path: str) -> list[dict]:
        assert method == "GET"
        calls.append(parse_qs(urlsplit(path).query))
        return [
            {"user_id": "u1", "topic_id": 1, "question_id": 5, "is_correct": True, "attempt_order": order}
            for order in next(pages)
        ]

    monkeypatch.setattr(db, "_call", page)

    assert [attempt.attempt_order for attempt in db.attempts("u1")] == [1, 2, 4]
    assert [query["attempt_order"] for query in calls] == [["gt.0"], ["gt.2"], ["gt.4"]]


def test_worker_upserts_the_summary_by_lecture(monkeypatch: pytest.MonkeyPatch) -> None:
    db = WorkerDB("https://example.supabase.co", "test-worker-key", "lectures")
    calls = []
    monkeypatch.setattr(db, "_call", lambda *args, **kwargs: calls.append((args, kwargs)))
    points = [{"chunk_id": "l3_s001", "text": "الذاكرة"}]

    db.save_summary(3, points)

    (method, path, body), kwargs = calls[0]
    assert (method, path) == ("POST", "/rest/v1/lecture_summaries?on_conflict=lecture_id")
    assert body["lecture_id"] == 3 and body["points"] == points and body["updated_at"]
    assert "resolution=merge-duplicates" in kwargs["prefer"]


def test_failing_job_is_retried_then_failed_and_the_worker_keeps_going(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(pipelines, "extract_file", lambda path, settings: [])
    jobs = [
        {"job_id": 4, "job_type": "lecture_slides", "lecture_id": 11, "tries": 1},
        {"job_id": 4, "job_type": "lecture_slides", "lecture_id": 11, "tries": 2},
        {"job_id": 5, "job_type": "quiz_attempt", "created_by": "u2", "payload": {"topic_id": 2}, "tries": 1},
    ]
    db = FakeDB(jobs)
    while main.run_once(db, SETTINGS):
        pass
    assert db.finished[0] == (4, "pending", "ValueError: no lecture text found in the")
    assert db.finished[1][:2] == (4, "failed")
    assert db.finished[2] == (5, "done", None)
    assert (11, "failed") in db.lecture_status


def test_unknown_job_type_fails() -> None:
    db = FakeDB([{"job_id": 6, "job_type": "video", "lecture_id": None, "tries": 9}])
    main.run_once(db, SETTINGS)
    assert db.finished[0][:2] == (6, "failed")


def test_quiz_drafts_take_the_best_chunk_per_topic(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    drafted = []

    def fake_question(chunk):  # noqa: ANN001, ANN202
        drafted.append(chunk.chunk_id)
        return {"topic_id": chunk.topic_id, "stem": "?", "choices": ["a", "b"], "answer_index": 0}

    monkeypatch.setattr(pipelines, "generate_quiz_question", fake_question)
    db = FakeDB([{"job_id": 7, "job_type": "lecture_slides", "lecture_id": 12, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert drafted == ["l12_s001", "l12_s002"]
    assert [q["lecture_id"] for q in db.questions] == [12, 12]


def test_quiz_drafts_drop_a_failed_key_and_store_the_agreement(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")

    def fake_question(chunk):  # noqa: ANN001, ANN202
        return {"topic_id": chunk.topic_id, "stem": chunk.chunk_id, "choices": ["a", "b"], "answer_index": 0}

    def fake_answer(stem, choices, excerpt, temperature):  # noqa: ANN001, ANN202
        return choices.index("a") if stem == "l12_s001" else choices.index("b")  # the second key is wrong

    monkeypatch.setattr(pipelines, "generate_quiz_question", fake_question)
    monkeypatch.setattr(pipelines, "check_answer_key", _check_with(fake_answer))
    db = FakeDB([{"job_id": 7, "job_type": "lecture_slides", "lecture_id": 12, "tries": 1}])
    main.run_once(db, {**SETTINGS, "answer_check_samples": 3})
    assert [(q["stem"], q["answer_agreement"]) for q in db.questions] == [("l12_s001", 1.0)]


def _check_with(ask):  # noqa: ANN001, ANN202
    from services.worker.answer_check import check_answer_key

    return lambda question, excerpt, settings: check_answer_key(question, excerpt, settings, ask)


def _no_question(chunk: object) -> dict:
    raise ValueError("quiz drafts are not under test here")


def test_lecture_job_stores_the_grounded_summary(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setattr(pipelines, "generate_quiz_question", _no_question)
    seen = []

    def fake_summary(chunks):  # noqa: ANN001, ANN202
        seen.extend((c.chunk_id, c.lecture_id) for c in chunks)
        return {"points": [{"chunk_id": chunks[1].chunk_id, "text": "Virtual memory"}]}

    monkeypatch.setattr(pipelines, "generate_lecture_summary", fake_summary)
    db = FakeDB([{"job_id": 8, "job_type": "lecture_slides", "lecture_id": 13, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(8, "done", None)]
    assert seen == [("l13_s001", 13), ("l13_s002", 13)]
    assert db.summaries == {13: [{"chunk_id": "l13_s002", "text": "Virtual memory"}]}


def test_lecture_job_stores_flashcards_tagged_with_the_predicted_topic(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setattr(pipelines, "generate_quiz_question", _no_question)
    monkeypatch.setattr(pipelines, "generate_lecture_summary", lambda chunks: {"points": []})
    asked = {}

    def fake_cards(chunks, *, max_cards):  # noqa: ANN001, ANN202
        asked["max_cards"] = max_cards
        asked["chunks"] = [(c.chunk_id, c.lecture_id, c.topic_id) for c in chunks]
        chunk = chunks[1]
        return [
            Flashcard(
                chunk.course_id,
                chunk.lecture_id,
                1,
                "TLB?",
                "A page table cache",
                chunk.chunk_id,
                chunk.topic_id,
            )
        ]

    monkeypatch.setattr(pipelines, "generate_flashcards", fake_cards)
    db = FakeDB([{"job_id": 10, "job_type": "lecture_slides", "lecture_id": 15, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(10, "done", None)]
    assert asked == {"max_cards": 3, "chunks": [("l15_s001", 15, 1), ("l15_s002", 15, 2)]}
    assert db.flashcards == {15: [Flashcard(7, 15, 1, "TLB?", "A page table cache", "l15_s002", 2)]}


def test_failed_flashcards_do_not_fail_the_lecture_job(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setattr(pipelines, "generate_quiz_question", _no_question)
    monkeypatch.setattr(pipelines, "generate_lecture_summary", lambda chunks: {"points": []})

    def bad_cards(chunks, *, max_cards):  # noqa: ANN001, ANN202
        raise pipelines.FlashcardGenerationError("Gemini returned invalid JSON")

    monkeypatch.setattr(pipelines, "generate_flashcards", bad_cards)
    db = FakeDB([{"job_id": 11, "job_type": "lecture_slides", "lecture_id": 16, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(11, "done", None)]
    assert db.flashcards == {} and len(db.chunks[16]) == 2


def test_worker_replaces_the_lectures_flashcards(monkeypatch: pytest.MonkeyPatch) -> None:
    db = WorkerDB("https://example.supabase.co", "test-worker-key", "lectures")
    calls = []
    monkeypatch.setattr(db, "_call", lambda *args, **kwargs: calls.append((args, kwargs)))

    db.save_flashcards(4, [Flashcard(7, 4, 1, "يعني إيه TLB؟", "cache لل page table", "l4_s001", 2)])
    db.save_flashcards(5, [])

    assert [call[0][:2] for call in calls] == [
        ("DELETE", "/rest/v1/flashcards?lecture_id=eq.4"),
        ("POST", "/rest/v1/flashcards"),
        ("DELETE", "/rest/v1/flashcards?lecture_id=eq.5"),
    ]
    assert calls[1][0][2] == [
        {
            "course_id": 7,
            "lecture_id": 4,
            "position": 1,
            "front": "يعني إيه TLB؟",
            "back": "cache لل page table",
            "chunk_id": "l4_s001",
            "topic_id": 2,
        }
    ]


def test_rejected_summary_does_not_fail_the_lecture_job(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setattr(pipelines, "generate_quiz_question", _no_question)

    def bad_summary(chunks):  # noqa: ANN001, ANN202
        raise pipelines.LectureSummaryError("excerpt not found in its cited chunk")

    monkeypatch.setattr(pipelines, "generate_lecture_summary", bad_summary)
    db = FakeDB([{"job_id": 9, "job_type": "lecture_slides", "lecture_id": 14, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(9, "done", None)]
    assert db.summaries == {} and len(db.chunks[14]) == 2


def test_segments_to_chunks_respects_word_and_time_limits() -> None:
    segments = [Segment(0, 2, "a b c"), Segment(2, 4, "d e f"), Segment(4, 6, "g"), Segment(100, 101, "h i")]
    chunks = segments_to_chunks(segments, 7, 3, {"max_words": 6, "max_seconds": 90})
    assert [c.chunk.text for c in chunks] == ["a b c d e f", "g", "h i"]
    assert [c.chunk.chunk_id for c in chunks] == ["l3_a0001", "l3_a0002", "l3_a0003"]
    assert (chunks[1].start_s, chunks[1].end_s) == (4, 6)


@pytest.mark.parametrize(("text", "lang"), [("ال cache", "mixed"), ("cache hit", "en"), ("الذاكرة", "ar")])
def test_text_lang(text: str, lang: str) -> None:
    assert text_lang(text) == lang


def test_load_settings_reads_the_named_configs(tmp_path: Path) -> None:
    (tmp_path / "t.yaml").write_text("min_words: 5\n", encoding="utf-8")
    (tmp_path / "c.yaml").write_text("max_words: 9\n", encoding="utf-8")
    (tmp_path / "p.yaml").write_text("target_mastery: 0.8\n", encoding="utf-8")
    config = tmp_path / "w.yaml"
    config.write_text(
        f"max_tries: 3\ntopics_config: {tmp_path / 't.yaml'}\nchunking_config: {tmp_path / 'c.yaml'}\n"
        f"study_plan_config: {tmp_path / 'p.yaml'}\n"
    )
    settings = main.load_settings(config)
    assert settings["topics"] == {"min_words": 5} and settings["chunking"] == {"max_words": 9}
    assert settings["study_plan"] == {"target_mastery": 0.8}


def test_quiz_drafts_keep_their_source_chunk_hint_and_explanation(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")

    def fake_question(chunk):  # noqa: ANN001, ANN202
        return {
            "topic_id": chunk.topic_id, "stem": "?", "choices": ["a", "b"], "answer_index": 0,
            "hint": "Look at the first slide.", "explanation": "The slide says a.",
        }  # fmt: skip

    monkeypatch.setattr(pipelines, "generate_quiz_question", fake_question)
    db = FakeDB([{"job_id": 7, "job_type": "lecture_slides", "lecture_id": 12, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert [q["chunk_id"] for q in db.questions] == ["l12_s001", "l12_s002"]
    assert {q["hint"] for q in db.questions} == {"Look at the first slide."}
    assert {q["explanation"] for q in db.questions} == {"The slide says a."}


def test_insert_questions_retries_without_feedback_columns_before_migration_0018() -> None:
    from services.worker.db import BackendError, WorkerDB

    sent: list[list[dict]] = []

    def fake_call(method: str, path: str, body: object = None, prefer: str = "") -> None:  # noqa: ARG001
        sent.append(body)  # type: ignore[arg-type]
        if any("hint" in row for row in body):  # type: ignore[union-attr]
            raise BackendError("column quiz_questions.hint does not exist")

    db = WorkerDB("https://example.test", "key", "lectures")
    db._call = fake_call  # type: ignore[method-assign]
    db.insert_questions([{"stem": "?", "hint": "h", "explanation": "e", "chunk_id": "c1"}])
    assert sent[-1] == [{"stem": "?"}]


def test_insert_questions_raises_other_errors() -> None:
    from services.worker.db import BackendError, WorkerDB

    def fake_call(method: str, path: str, body: object = None, prefer: str = "") -> None:  # noqa: ARG001
        raise BackendError("down")

    db = WorkerDB("https://example.test", "key", "lectures")
    db._call = fake_call  # type: ignore[method-assign]
    with pytest.raises(BackendError):
        db.insert_questions([{"stem": "?"}])


class _FakeResponse:
    def __init__(self, payload: dict) -> None:
        self.payload = payload

    def __enter__(self) -> "_FakeResponse":
        return self

    def __exit__(self, *args: object) -> None:
        return None

    def read(self) -> bytes:
        import json

        return json.dumps(self.payload).encode("utf-8")


def test_lecture_job_records_gemini_tokens_for_cost_tracking(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setenv("GEMINI_MODEL", "gemini-test")
    monkeypatch.setattr(pipelines, "generate_quiz_question", _no_question)
    monkeypatch.setattr(pipelines, "generate_flashcards", lambda chunks, max_cards: [])
    payload = {
        "candidates": [{"finishReason": "STOP", "content": {"parts": [{"text": '{"points": []}'}]}}],
        "usageMetadata": {"promptTokenCount": 900, "candidatesTokenCount": 120, "thoughtsTokenCount": 30},
    }
    monkeypatch.setattr(
        "services.worker.gemini.urllib.request.urlopen", lambda request, timeout: _FakeResponse(payload)
    )
    db = FakeDB([{"job_id": 9, "job_type": "lecture_slides", "lecture_id": 14, "tries": 1}])
    main.run_once(db, SETTINGS)
    assert db.finished == [(9, "done", None)]
    assert db.llm_calls == [
        {
            "model": "gemini-test",
            "input_tokens": 900,
            "output_tokens": 150,
            "lecture_id": 14,
            "feature": "lecture_processing",
        }
    ]


def test_cost_tracking_failure_does_not_fail_the_lecture_job(monkeypatch: pytest.MonkeyPatch) -> None:
    from services.worker import gemini

    def broken(row: dict) -> None:
        raise RuntimeError("llm_calls table missing")

    with gemini.track_usage(broken):
        gemini._report_usage("m", {"usageMetadata": {"promptTokenCount": 1}})
    assert gemini.usage_row("m", {"usageMetadata": {"promptTokenCount": "x"}}) == {
        "model": "m",
        "input_tokens": 0,
        "output_tokens": 0,
    }
