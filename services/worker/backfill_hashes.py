"""Save the file hash of finished lectures stored before shared processing existed (migration 0014).

New uploads get their hash from the API, and the worker fills in a missing one whenever it processes a
lecture. Lectures that were already done never pass through the worker again, so a classmate's upload of
the same file would be processed a second time. Run this once after applying migration 0014:

    python -m services.worker.backfill_hashes --limit 500

Settings: the worker's env vars SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and SUPABASE_LECTURE_BUCKET.
"""

import argparse
import logging
import os
from typing import Protocol

from services.worker.db import BackendError, WorkerDB
from services.worker.main import REQUIRED_ENV
from services.worker.pipelines import remember_hash

LOGGER = logging.getLogger(__name__)


class HashDatabase(Protocol):
    def lectures_without_hash(self, limit: int) -> list[dict]: ...
    def download(self, storage_path: str) -> bytes: ...
    def set_lecture_hash(self, lecture_id: int, content_sha256: str) -> None: ...


def backfill(db: HashDatabase, limit: int) -> int:
    """Hash up to `limit` finished lectures that have no hash; returns how many were hashed."""
    hashed = 0
    for lecture in db.lectures_without_hash(limit):
        try:
            data = db.download(lecture["storage_path"])
        except BackendError:
            LOGGER.warning("lecture %s: file not downloadable, skipped", lecture["lecture_id"])
            continue
        remember_hash(lecture, data, db)
        hashed += 1
    LOGGER.info("hashed %d lectures", hashed)
    return hashed


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--limit", type=int, default=500, help="most lectures to hash in this run")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    missing = [key for key in REQUIRED_ENV if not os.environ.get(key, "").strip()]
    if missing:
        raise SystemExit(f"missing env vars: {', '.join(missing)} (see .env.example)")
    backfill(WorkerDB(*(os.environ[key].strip() for key in REQUIRED_ENV)), args.limit)


if __name__ == "__main__":
    main()
