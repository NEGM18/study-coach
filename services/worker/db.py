"""Supabase calls the worker makes with the service-role key: Data API (PostgREST), RPCs and Storage."""

import json
import logging
import urllib.error
import urllib.parse
import urllib.request
from datetime import UTC, datetime
from typing import Any

from ml_core.schemas import Attempt, Topic

LOGGER = logging.getLogger(__name__)
TIMEOUT_SECONDS = 60
DOWNLOAD_TIMEOUT_SECONDS = 300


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

    def finish_job(self, job_id: int, status: str, error: str | None = None) -> None:
        body = {"status": status, "error": error, "updated_at": datetime.now(UTC).isoformat()}
        self._call("PATCH", f"/rest/v1/jobs?job_id=eq.{int(job_id)}", body)

    def lecture(self, lecture_id: int) -> dict:
        query = f"lecture_id=eq.{int(lecture_id)}&select=lecture_id,course_id,source_type,storage_path"
        rows = self._call("GET", f"/rest/v1/lectures?{query}")
        if not rows:
            raise BackendError(f"lecture {lecture_id} not found")
        return rows[0]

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
        if rows:
            self._call("POST", "/rest/v1/quiz_questions", rows, prefer="return=minimal")

    def attempts(self, user_id: str) -> list[Attempt]:
        columns = (
            "user_id,topic_id,question_id,attempt_order,is_correct,response_time_ms,attempt_count,hint_count"
        )
        query = f"user_id=eq.{urllib.parse.quote(user_id)}&select={columns}&order=attempt_order.asc"
        return [Attempt(**row) for row in self._call("GET", f"/rest/v1/quiz_attempts?{query}")]

    def upsert_mastery(self, user_id: str, topic_id: int, mastery: float) -> None:
        row = {"user_id": user_id, "topic_id": int(topic_id), "mastery": mastery}
        row["updated_at"] = datetime.now(UTC).isoformat()
        prefer = "resolution=merge-duplicates,return=minimal"
        self._call("POST", "/rest/v1/topic_mastery?on_conflict=user_id,topic_id", [row], prefer=prefer)
