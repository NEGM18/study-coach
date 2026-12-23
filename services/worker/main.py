"""Study Coach worker (issue #38): takes jobs from the `jobs` table one at a time and runs them.

A failed job is retried until it has been tried `max_tries` times, then marked `failed` with its error; the
worker keeps running either way. Settings: env vars SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
SUPABASE_LECTURE_BUCKET (plus GEMINI_API_KEY and the *_MODEL_VERSION vars), and services/worker/config.yaml.

The Supabase Edge Function (the app's API) hands lecture and quiz jobs to this worker over HTTP when
WORKER_SECRET is set (services/worker/server.py), so Models A, B and C run on the app's path. The worker keeps
polling the jobs table as well, so a job is picked up even if the hand-off call was lost.

Run:
    python -m services.worker.main --config services/worker/config.yaml
    python -m services.worker.main --config services/worker/config.yaml --once   # one job, then exit
"""

import argparse
import logging
import os
import threading
from collections.abc import Callable
from datetime import UTC, datetime
from pathlib import Path

import yaml

from services.worker import models
from services.worker.db import WorkerDB
from services.worker.pipelines import process_job
from services.worker.server import start_server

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
    run_claimed(db, job, settings)
    return True


def run_claimed(db: WorkerDB, job: dict, settings: dict) -> bool:
    """Run a job this worker has claimed; True when it ended done. Failures are recorded, never raised."""
    payload = dict(job.get("payload") or {})
    if payload.get("path") == "gemini":
        # The Edge Function is processing this one with Gemini (the worker looked unreachable); leave it be.
        LOGGER.info("job %s is on the Gemini path; skipped", job["job_id"])
        return False
    LOGGER.info("job %s (%s): try %s", job["job_id"], job["job_type"], job["tries"])
    is_lecture = job["job_type"] != "quiz_attempt"
    progress = _payload_writer(db, job, payload) if is_lecture else _no_progress
    progress(None)
    stop = threading.Event()
    if is_lecture and hasattr(db, "touch_job"):
        threading.Thread(target=_heartbeat, args=(db, job["job_id"], settings, stop), daemon=True).start()
    try:
        summary = process_job(job, db, settings, progress)
    except Exception as exc:  # noqa: BLE001 - any failure must be recorded, and the worker must keep running
        LOGGER.exception("job %s failed", job["job_id"])
        record_failure(db, job, exc, settings)
        return False
    finally:
        stop.set()
    progress("done")
    db.finish_job(job["job_id"], "done")
    LOGGER.info("job %s done on the worker path (%s): %s", job["job_id"], _versions(), summary)
    return True


def _no_progress(stage: str | None) -> None:
    return None


def _versions() -> str:
    return ", ".join(f"{m}={os.environ.get(v, 'stub') or 'stub'}" for m, v in models.MODEL_ENV_VARS.items())


def _payload_writer(db: WorkerDB, job: dict, payload: dict) -> Callable[[str | None], None]:
    """Records the stage and the models that ran in jobs.payload; the Edge Function reads it for the app."""

    def write(stage: str | None) -> None:
        if not hasattr(db, "save_job_payload"):
            return
        payload["path"] = "worker"
        payload["models"] = {m: os.environ.get(v, "stub") or "stub" for m, v in models.MODEL_ENV_VARS.items()}
        if stage is not None:
            payload.update(stage=stage, stage_at=datetime.now(UTC).isoformat(), stage_errors=0)
        try:
            db.save_job_payload(job["job_id"], payload)
        except Exception:  # noqa: BLE001 - progress is for display; the job itself goes on
            LOGGER.warning("job %s: could not save stage %s", job["job_id"], stage)

    return write


def _heartbeat(db: WorkerDB, job_id: int, settings: dict, stop: threading.Event) -> None:
    while not stop.wait(float(settings.get("heartbeat_seconds", 30))):
        try:
            db.touch_job(job_id)
        except Exception:  # noqa: BLE001 - a missed beat only matters if many are missed
            LOGGER.warning("job %s: heartbeat failed", job_id)


def record_failure(db: WorkerDB, job: dict, exc: Exception, settings: dict) -> None:
    error = f"{type(exc).__name__}: {exc}"[: int(settings["error_chars"])]
    is_final = int(job["tries"]) >= int(settings["max_tries"])
    db.finish_job(job["job_id"], "failed" if is_final else "pending", error)
    if job.get("lecture_id") is not None:
        try:
            db.set_lecture_status(int(job["lecture_id"]), "failed" if is_final else "pending")
        except Exception:  # noqa: BLE001 - the job row already holds the error
            LOGGER.exception("could not update lecture %s status", job["lecture_id"])


def run_forever(db: WorkerDB, settings: dict, wake: threading.Event | None = None) -> None:
    wake = wake or threading.Event()
    while True:
        try:
            has_job = run_once(db, settings)
        except Exception:  # noqa: BLE001 - e.g. Supabase unreachable while claiming; try again later
            LOGGER.exception("could not claim a job")
            has_job = False
        if not has_job:
            # A hand-off from the Edge Function ends the wait early.
            wake.wait(float(settings["poll_seconds"]))
            wake.clear()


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
    model_configs = settings.get("model_configs", {})
    models.pull_missing_weights(model_configs, os.environ)
    choices = models.apply_choices(model_configs)
    if args.once:
        run_once(db, settings)
        return
    wake = threading.Event()
    start_server(db, settings, choices, wake)
    run_forever(db, settings, wake)


if __name__ == "__main__":
    main()
