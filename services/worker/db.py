"""Supabase calls the worker makes with the service-role key: Data API (PostgREST), RPCs and Storage."""

import json
import logging
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import asdict
from datetime import UTC, datetime
from typing import Any

from ml_core.schemas import Attempt, Flashcard, StudyPlanItem, SummaryPoint, Topic, TopicMastery

LOGGER = logging.getLogger(__name__)
TIMEOUT_SECONDS = 60
DOWNLOAD_TIMEOUT_SECONDS = 300
FEEDBACK_COLUMNS = ("hint", "explanation", "chunk_id")  # added by migration 0018


def _now() -> str:
    return datetime.now(UTC).isoformat()


class BackendError(RuntimeError):
    """Supabase answered with an error or could not be reached."""


class WorkerDB:
    """Every table the worker reads or writes. Tests replace this class with an in-memory fake."""

    def __init__(self, supabase_url: str, service_role_key: str, lecture_bucket: str) -> None:
        self.base = supabase_url.rstrip("/")
        self.key = service_role_key
        self.bucket = lecture_bucket

    def _call(self, method: str, path: str, body: Any = None, prefer: str = "") -> Any:
        headers = {
            "apikey": self.key,
            "Authorization": f"Bearer {self.key}",
            "Content-Type": "application/json",
        }
        if prefer:
            headers["Prefer"] = prefer
        data = None if body is None else json.dumps(body, ensure_ascii=False).encode("utf-8")
        request = urllib.request.Request(self.base + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
                raw = response.read()
        except urllib.error.HTTPError as exc:
            raise BackendError(f"{method} {path.split('?')[0]} failed with HTTP {exc.code}") from exc
        except OSError as exc:
            raise BackendError(f"{method} {path.split('?')[0]} could not reach Supabase") from exc
        return json.loads(raw) if raw else None

    def claim_job(self) -> dict | None:
        rows = self._call("POST", "/rest/v1/rpc/worker_claim_job", {})
        return rows[0] if rows else None

    def job(self, job_id: int) -> dict | None:
        query = f"job_id=eq.{int(job_id)}&select=job_id,job_type,status,lecture_id,created_by,payload,tries"
        rows = self._call("GET", f"/rest/v1/jobs?{query}")
        return rows[0] if rows else None

    def claim_job_by_id(self, job_id: int, tries: int) -> dict | None:
        """Take one named pending job, as worker_claim_job takes the oldest; None if someone else has it."""
        body = {"status": "running", "tries": int(tries) + 1, "error": None, "updated_at": _now()}
        query = f"job_id=eq.{int(job_id)}&status=eq.pending&tries=eq.{int(tries)}"
        rows = self._call("PATCH", f"/rest/v1/jobs?{query}", body, prefer="return=representation")
        return rows[0] if rows else None

    def touch_job(self, job_id: int) -> None:
        """Heartbeat: tells the Edge Function this job is still being worked on."""
        self._call(
            "PATCH", f"/rest/v1/jobs?job_id=eq.{int(job_id)}&status=eq.running", {"updated_at": _now()}
        )

    def save_job_payload(self, job_id: int, payload: dict) -> None:
        body = {"payload": payload, "updated_at": _now()}
        self._call("PATCH", f"/rest/v1/jobs?job_id=eq.{int(job_id)}", body)

    def finish_job(self, job_id: int, status: str, error: str | None = None) -> None:
        body = {"status": status, "error": error, "updated_at": datetime.now(UTC).isoformat()}
        self._call("PATCH", f"/rest/v1/jobs?job_id=eq.{int(job_id)}", body)

    def lecture(self, lecture_id: int) -> dict:
        # select=* so this works whether or not migration 0014 (content_sha256) is applied yet.
        query = f"lecture_id=eq.{int(lecture_id)}&select=*"
        rows = self._call("GET", f"/rest/v1/lectures?{query}")
        if not rows:
            raise BackendError(f"lecture {lecture_id} not found")
        keep = ("lecture_id", "course_id", "source_type", "storage_path", "content_sha256")
        return {key: rows[0][key] for key in keep if key in rows[0]}

    def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None:
        """Fill in a lecture's file hash once (migration 0014); never overwrites one."""
        body = {"p_lecture_id": int(lecture_id), "p_content_sha256": content_sha256}
        self._call("POST", "/rest/v1/rpc/worker_set_lecture_hash", body)

    def lectures_without_hash(self, limit: int) -> list[dict]:
        """Finished lectures stored before shared processing existed, oldest first."""
        query = (
            "content_sha256=is.null&status=eq.done&select=lecture_id,course_id,storage_path,content_sha256"
            f"&order=lecture_id&limit={int(limit)}"
        )
        return self._call("GET", f"/rest/v1/lectures?{query}")

    def set_lecture_status(self, lecture_id: int, status: str) -> None:
        self._call("PATCH", f"/rest/v1/lectures?lecture_id=eq.{int(lecture_id)}", {"status": status})

    def download(self, storage_path: str) -> bytes:
        path = urllib.parse.quote(storage_path.lstrip("/"))
        request = urllib.request.Request(
            f"{self.base}/storage/v1/object/{self.bucket}/{path}",
            headers={"apikey": self.key, "Authorization": f"Bearer {self.key}"},
        )
        try:
            with urllib.request.urlopen(request, timeout=DOWNLOAD_TIMEOUT_SECONDS) as response:
                return response.read()
        except (urllib.error.HTTPError, OSError) as exc:
            raise BackendError("lecture file download failed") from exc

    def course_topics(self, course_id: int) -> list[Topic]:
        query = f"course_id=eq.{int(course_id)}&select=topic_id,course_id,name,description&order=topic_id"
        return [Topic(**row) for row in self._call("GET", f"/rest/v1/course_topics?{query}")]

    def save_lecture_chunks(self, lecture_id: int, rows: list[dict]) -> int:
        body = {"p_lecture_id": int(lecture_id), "p_chunks": rows}
        return int(self._call("POST", "/rest/v1/rpc/worker_save_lecture_chunks", body))

    def insert_questions(self, rows: list[dict]) -> None:
        """Insert quiz rows; before migration 0018 they are saved without hint, explanation and chunk_id."""
        if not rows:
            return
        try:
            self._call("POST", "/rest/v1/quiz_questions", rows, prefer="return=minimal")
        except BackendError:
            if not any(key in row for row in rows for key in FEEDBACK_COLUMNS):
                raise
            LOGGER.warning("quiz questions saved without feedback columns (apply migration 0018)")
            plain = [{k: v for k, v in row.items() if k not in FEEDBACK_COLUMNS} for row in rows]
            self._call("POST", "/rest/v1/quiz_questions", plain, prefer="return=minimal")

    def save_flashcards(self, lecture_id: int, cards: list[Flashcard]) -> None:
        """Replace the lecture's deck; a re-processed lecture gets fresh cards."""
        self._call("DELETE", f"/rest/v1/flashcards?lecture_id=eq.{int(lecture_id)}", prefer="return=minimal")
        if cards:
            self._call(
                "POST", "/rest/v1/flashcards", [asdict(card) for card in cards], prefer="return=minimal"
            )

    def record_llm_call(self, row: dict) -> None:
        """One Gemini call's token counts, for cost tracking (public.llm_calls)."""
        self._call("POST", "/rest/v1/llm_calls", row, prefer="return=minimal")

    def save_summary(self, lecture_id: int, points: list[SummaryPoint]) -> None:
        """Insert or replace the lecture's summary; a re-processed lecture gets a fresh one."""
        body = {"lecture_id": int(lecture_id), "points": points, "updated_at": datetime.now(UTC).isoformat()}
        prefer = "resolution=merge-duplicates,return=minimal"
        self._call("POST", "/rest/v1/lecture_summaries?on_conflict=lecture_id", body, prefer=prefer)

    def attempts(self, user_id: str) -> list[Attempt]:
        columns = (
            "user_id,topic_id,question_id,attempt_order,is_correct,response_time_ms,attempt_count,hint_count"
        )
        history: list[Attempt] = []
        after = 0
        # PostgREST caps response size even when a student has more attempts.
        while True:
            query = (
                f"user_id=eq.{urllib.parse.quote(user_id)}&select={columns}"
                f"&attempt_order=gt.{after}&order=attempt_order.asc"
            )
            rows = self._call("GET", f"/rest/v1/quiz_attempts?{query}")
            if not rows:
                return history
            history.extend(Attempt(**row) for row in rows)
            after = history[-1].attempt_order

    def topic_course(self, topic_id: int) -> int:
        query = f"topic_id=eq.{int(topic_id)}&select=course_id&limit=1"
        rows = self._call("GET", f"/rest/v1/course_topics?{query}")
        if not rows:
            raise BackendError(f"topic {topic_id} not found")
        return int(rows[0]["course_id"])

    def course_mastery(self, user_id: str, course_id: int) -> list[TopicMastery]:
        query = urllib.parse.urlencode(
            {
                "select": "user_id,topic_id,mastery,updated_at,course_topics!inner(course_id)",
                "user_id": f"eq.{user_id}",
                "course_topics.course_id": f"eq.{course_id}",
            }
        )
        return [
            TopicMastery(
                row["user_id"], row["topic_id"], row["mastery"], datetime.fromisoformat(row["updated_at"])
            )
            for row in self._call("GET", f"/rest/v1/topic_mastery?{query}")
        ]

    def save_mastery_and_plan(
        self, course_id: int, mastery: TopicMastery, previous: list[TopicMastery], plan: list[StudyPlanItem]
    ) -> int:
        body = {
            "p_user_id": mastery.user_id,
            "p_course_id": course_id,
            "p_topic_id": mastery.topic_id,
            "p_mastery": mastery.mastery,
            "p_seen_updates": {
                str(row.topic_id): row.updated_at.isoformat()
                for row in previous
                if row.updated_at is not None
            },
            "p_items": [
                {
                    "topic_id": item.topic_id,
                    "position": item.position,
                    "action": item.action,
                    "minutes": item.minutes,
                    "mastery": item.mastery,
                }
                for item in plan
            ],
        }
        return int(self._call("POST", "/rest/v1/rpc/worker_save_mastery_and_plan", body))
