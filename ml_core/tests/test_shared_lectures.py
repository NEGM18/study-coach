"""Shared processing for a class (migration 0014): the worker saves each lecture's file hash so a classmate's
later upload of the same file shares that lecture instead of being processed again."""

import hashlib

import pytest

from ml_core.tests.test_worker import SETTINGS, FakeDB, offline  # noqa: F401 (autouse: no models, no network)
from services.worker import backfill_hashes, main, pipelines
from services.worker.db import BackendError, WorkerDB

FILE_HASH = hashlib.sha256(b"%PDF fake").hexdigest()


def test_processing_a_lecture_without_a_hash_saves_its_file_hash() -> None:
    db = FakeDB([{"job_id": 1, "job_type": "lecture_slides", "lecture_id": 10, "tries": 1}])

    assert main.run_once(db, SETTINGS) is True

    assert db.finished == [(1, "done", None)]
    assert db.hashes == {10: FILE_HASH}


def test_a_lecture_that_has_a_hash_keeps_it() -> None:
    db = FakeDB([])
    lecture = {"lecture_id": 10, "content_sha256": "a" * 64}

    pipelines.remember_hash(lecture, b"other bytes", db)

    assert db.hashes == {}


def test_a_failed_hash_save_never_fails_the_lecture() -> None:
    class NoHashDB(FakeDB):
        def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None:
            raise BackendError("migration 0014 not applied")

    db = NoHashDB([{"job_id": 1, "job_type": "lecture_slides", "lecture_id": 10, "tries": 1}])

    assert main.run_once(db, SETTINGS) is True
    assert db.finished == [(1, "done", None)]


def test_worker_db_saves_the_hash_through_its_function(monkeypatch: pytest.MonkeyPatch) -> None:
    db = WorkerDB("https://example.supabase.co", "test-worker-key", "lectures")
    calls = []
    monkeypatch.setattr(db, "_call", lambda *args, **kwargs: calls.append(args))

    db.set_lecture_hash(3, FILE_HASH)

    assert calls == [
        ("POST", "/rest/v1/rpc/worker_set_lecture_hash", {"p_lecture_id": 3, "p_content_sha256": FILE_HASH})
    ]


def test_worker_db_reads_lectures_with_or_without_the_hash_column(monkeypatch: pytest.MonkeyPatch) -> None:
    db = WorkerDB("https://example.supabase.co", "test-worker-key", "lectures")
    row = {"lecture_id": 3, "course_id": 7, "source_type": "pdf", "storage_path": "7/a.pdf", "title": "x"}
    paths = []

    def fake_call(method: str, path: str, *args: object, **kwargs: object) -> list[dict]:
        paths.append(path)
        return [row]

    monkeypatch.setattr(db, "_call", fake_call)

    assert db.lecture(3) == {"lecture_id": 3, "course_id": 7, "source_type": "pdf", "storage_path": "7/a.pdf"}
    row["content_sha256"] = FILE_HASH
    assert db.lecture(3)["content_sha256"] == FILE_HASH
    assert all("select=*" in path for path in paths)  # no named column that an older database lacks


def test_backfill_hashes_finished_lectures_and_skips_missing_files() -> None:
    class BackfillDB:
        def __init__(self) -> None:
            self.hashes: dict[int, str] = {}

        def lectures_without_hash(self, limit: int) -> list[dict]:
            rows = [
                {"lecture_id": 1, "storage_path": "7/a.pdf", "content_sha256": None},
                {"lecture_id": 2, "storage_path": "7/gone.pdf", "content_sha256": None},
            ]
            return rows[:limit]

        def download(self, storage_path: str) -> bytes:
            if "gone" in storage_path:
                raise BackendError("lecture file download failed")
            return b"%PDF fake"

        def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None:
            self.hashes[lecture_id] = content_sha256

    db = BackfillDB()

    assert backfill_hashes.backfill(db, limit=10) == 1
    assert db.hashes == {1: FILE_HASH}
