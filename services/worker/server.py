"""A small HTTP door into the worker, so the Supabase Edge Function can hand it jobs (gaps.md F12-F15).

    GET  /health            -> which model versions run, and whether any stepped down for missing weights
    POST /jobs/<job_id>/run -> quiz_attempt: claimed and run now (Model A), answers when mastery is saved
                               lecture_*:   wakes the poll loop, which claims it (Models B and C), answers 202

POST needs `Authorization: Bearer <WORKER_SECRET>`; the same secret is set on the Edge Function. Without
WORKER_SECRET the server does not start and the worker only polls, as before. Port: WORKER_PORT, else PORT
(set by Railway), else 8080. Standard library only, so the worker image gains no web framework.
"""

import hmac
import json
import logging
import os
import re
import threading
from collections.abc import Callable, Mapping
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

LOGGER = logging.getLogger(__name__)
RUN_PATH = re.compile(r"^/jobs/(\d{1,12})/run$")
DEFAULT_PORT = 8080


def handle(
    method: str,
    path: str,
    auth: str,
    *,
    db: Any,
    settings: dict,
    choices: Mapping[str, Any],
    secret: str,
    wake: threading.Event,
    run_claimed: Callable[[Any, dict, dict], bool],
) -> tuple[int, dict]:
    """One request -> (HTTP status, JSON body). Kept free of sockets so tests can call it directly."""
    if method == "GET" and path == "/health":
        degraded = any(c.is_degraded for c in choices.values())
        return 200, {
            "status": "degraded" if degraded else "ok",
            "models": {model: choice.as_dict() for model, choice in choices.items()},
        }
    match = RUN_PATH.match(path)
    if method != "POST" or match is None:
        return 404, {"detail": "Not found"}
    if not secret or not hmac.compare_digest(auth.encode(), f"Bearer {secret}".encode()):
        return 401, {"detail": "Worker secret required"}
    job = db.job(int(match.group(1)))
    if job is None:
        return 404, {"detail": "Job not found"}
    if job["job_type"] != "quiz_attempt":
        if job["status"] in {"pending", "running"}:
            wake.set()
            return 202, {"job_id": job["job_id"], "status": job["status"], "path": "worker"}
        return 409, {"job_id": job["job_id"], "status": job["status"]}
    if job["status"] != "pending":
        return 409, {"job_id": job["job_id"], "status": job["status"]}
    claimed = db.claim_job_by_id(job["job_id"], int(job["tries"]))
    if claimed is None:
        return 409, {"job_id": job["job_id"], "status": "running"}
    is_done = run_claimed(db, claimed, settings)
    versions = {model: choice.active for model, choice in choices.items()}
    if not is_done:
        return 500, {"job_id": job["job_id"], "status": "failed", "models": versions}
    return 200, {"job_id": job["job_id"], "status": "done", "path": "worker", "models": versions}


def start_server(db: Any, settings: dict, choices: Mapping[str, Any], wake: threading.Event) -> None:
    """Serve in a background thread; a no-op without WORKER_SECRET."""
    secret = os.environ.get("WORKER_SECRET", "").strip()
    if not secret:
        LOGGER.warning("WORKER_SECRET is not set: no HTTP hand-off, the worker only polls the jobs table")
        return
    from services.worker.main import run_claimed  # local: main imports this module

    port = int(os.environ.get("WORKER_PORT") or os.environ.get("PORT") or DEFAULT_PORT)

    class Handler(BaseHTTPRequestHandler):
        def _answer(self, method: str) -> None:
            try:
                status, body = handle(
                    method,
                    self.path.split("?", 1)[0],
                    self.headers.get("Authorization", ""),
                    db=db,
                    settings=settings,
                    choices=choices,
                    secret=secret,
                    wake=wake,
                    run_claimed=run_claimed,
                )
            except Exception:  # noqa: BLE001 - e.g. Supabase unreachable; the Edge Function falls back
                LOGGER.exception("request %s %s failed", method, self.path)
                status, body = 503, {"detail": "Worker temporarily unavailable"}
            data = json.dumps(body).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self) -> None:  # noqa: N802 - http.server naming
            self._answer("GET")

        def do_POST(self) -> None:  # noqa: N802 - http.server naming
            self._answer("POST")

        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002 - signature from the base class
            LOGGER.info("http %s", format % args)

    server = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    threading.Thread(target=server.serve_forever, daemon=True, name="worker-http").start()
    LOGGER.info("hand-off server listening on port %d", port)
