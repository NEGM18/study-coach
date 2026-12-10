"""Study Coach worker (issue #38): takes jobs from the `jobs` table one at a time and runs them.

A failed job is retried until it has been tried `max_tries` times, then marked `failed` with its error; the
worker keeps running either way. Settings: env vars SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
SUPABASE_LECTURE_BUCKET (plus GEMINI_API_KEY and the *_MODEL_VERSION vars), and services/worker/config.yaml.

Run:
    python -m services.worker.main --config services/worker/config.yaml
    python -m services.worker.main --config services/worker/config.yaml --once   # one job, then exit
"""

import argparse
import logging
import os
import time
from pathlib import Path

import yaml

from services.worker.db import WorkerDB
from services.worker.pipelines import process_job

LOGGER = logging.getLogger(__name__)
REQUIRED_ENV = ("SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_LECTURE_BUCKET")


def load_settings(config_path: Path) -> dict:
    """Worker YAML plus the topics cleaning and speech chunking YAMLs it names."""
    settings = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    settings["topics"] = yaml.safe_load(Path(settings["topics_config"]).read_text(encoding="utf-8"))
    settings["chunking"] = yaml.safe_load(Path(settings["chunking_config"]).read_text(encoding="utf-8"))
    plan_config = Path(settings.get("study_plan_config", "ml/knowledge/configs/study_plan.yaml"))
    settings["study_plan"] = yaml.safe_load(plan_config.read_text(encoding="utf-8"))
    return settings


def run_once(db: WorkerDB, settings: dict) -> bool:
    """Claim and run one job. Returns False when the queue was empty."""
    job = db.claim_job()
    if job is None:
        return False
    LOGGER.info("job %s (%s): try %s", job["job_id"], job["job_type"], job["tries"])
    try:
        summary = process_job(job, db, settings)
    except Exception as exc:  # noqa: BLE001 - any failure must be recorded, and the worker must keep running
        LOGGER.exception("job %s failed", job["job_id"])
        record_failure(db, job, exc, settings)
        return True
    db.finish_job(job["job_id"], "done")
    LOGGER.info("job %s done: %s", job["job_id"], summary)
    return True


def record_failure(db: WorkerDB, job: dict, exc: Exception, settings: dict) -> None:
    error = f"{type(exc).__name__}: {exc}"[: int(settings["error_chars"])]
    is_final = int(job["tries"]) >= int(settings["max_tries"])
    db.finish_job(job["job_id"], "failed" if is_final else "pending", error)
    if job.get("lecture_id") is not None:
        try:
            db.set_lecture_status(int(job["lecture_id"]), "failed" if is_final else "pending")
        except Exception:  # noqa: BLE001 - the job row already holds the error
            LOGGER.exception("could not update lecture %s status", job["lecture_id"])


def run_forever(db: WorkerDB, settings: dict) -> None:
    while True:
        try:
            has_job = run_once(db, settings)
        except Exception:  # noqa: BLE001 - e.g. Supabase unreachable while claiming; try again later
            LOGGER.exception("could not claim a job")
            has_job = False
        if not has_job:
            time.sleep(float(settings["poll_seconds"]))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("services/worker/config.yaml"))
    parser.add_argument("--once", action="store_true", help="run at most one job, then exit")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    missing = [key for key in REQUIRED_ENV if not os.environ.get(key, "").strip()]
    if missing:
        raise SystemExit(f"missing env vars: {', '.join(missing)} (see .env.example)")
    db = WorkerDB(*(os.environ[key].strip() for key in REQUIRED_ENV))
    settings = load_settings(args.config)
    if args.once:
        run_once(db, settings)
    else:
        run_forever(db, settings)


if __name__ == "__main__":
    main()
