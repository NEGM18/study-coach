"""Staging smoke test (issue #39): the API is healthy, and one PDF upload is processed by the worker.

    python -m scripts.smoke_test --base-url https://<staging-api-host> --require-upload

With --require-upload, the run succeeds only when both the lecture and its worker job reach done. Set the
staging SUPABASE_URL and SUPABASE_ANON_KEY and the enrolled test student's SMOKE_EMAIL, SMOKE_PASSWORD, and
SMOKE_COURSE_ID. For a manual health check without upload settings, omit --require-upload.
"""

import argparse
import logging
import os
import sys
import time
from collections.abc import Callable
from functools import partial

import httpx

LOGGER = logging.getLogger(__name__)
LOGIN_ENV = ("SUPABASE_URL", "SUPABASE_ANON_KEY", "SMOKE_EMAIL", "SMOKE_PASSWORD", "SMOKE_COURSE_ID")
PDF_TEXT = "Smoke test: process scheduling, round robin and the time quantum."


class SmokeError(RuntimeError):
    """A smoke check failed."""


def check_health(client: httpx.Client, base_url: str) -> None:
    response = client.get(f"{base_url}/api/v1/health")
    if response.status_code != 200 or response.json().get("status") != "ok":
        raise SmokeError(f"health returned HTTP {response.status_code}")


def sign_in(client: httpx.Client, supabase_url: str, anon_key: str, email: str, password: str) -> str:
    """Access token for the test student (Supabase password sign-in with the public anon key)."""
    response = client.post(
        f"{supabase_url.rstrip('/')}/auth/v1/token",
        params={"grant_type": "password"},
        headers={"apikey": anon_key},
        json={"email": email, "password": password},
    )
    if response.status_code != 200:
        raise SmokeError(f"sign-in returned HTTP {response.status_code}")
    return response.json()["access_token"]


def minimal_pdf(text: str) -> bytes:
    """A one-page PDF holding `text` (ASCII), so the test needs no file and no PDF library."""
    stream = f"BT /F1 18 Tf 72 720 Td ({text}) Tj ET".encode("ascii")
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R "
        b"/Resources << /Font << /F1 5 0 R >> >> >>",
        b"<< /Length %d >>\nstream\n%s\nendstream" % (len(stream), stream),
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]
    body, offsets = b"%PDF-1.4\n", []
    for number, content in enumerate(objects, start=1):
        offsets.append(len(body))
        body += b"%d 0 obj\n%s\nendobj\n" % (number, content)
    xref = b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    xref += b"".join(b"%010d 00000 n \n" % offset for offset in offsets)
    trailer = b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, len(body))
    return body + xref + trailer


def upload_pdf(client: httpx.Client, base_url: str, token: str, course_id: int) -> tuple[int, int]:
    """Return the lecture and worker job IDs assigned to this upload."""
    response = client.post(
        f"{base_url}/api/v1/lectures",
        params={"course_id": course_id, "title": "Smoke test", "source_type": "pdf"},
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/pdf"},
        content=minimal_pdf(PDF_TEXT),
    )
    if response.status_code != 202:
        raise SmokeError(f"upload returned HTTP {response.status_code}: {response.text[:200]}")
    queued = response.json()
    return int(queued["lecture_id"]), int(queued["job_id"])


def read_job_status(
    client: httpx.Client, supabase_url: str, anon_key: str, token: str, *, lecture_id: int, job_id: int
) -> str:
    response = client.get(
        f"{supabase_url.rstrip('/')}/rest/v1/jobs",
        params={"select": "status", "job_id": f"eq.{job_id}", "lecture_id": f"eq.{lecture_id}"},
        headers={"apikey": anon_key, "Authorization": f"Bearer {token}"},
    )
    if response.status_code != 200:
        raise SmokeError(f"worker job {job_id} lookup returned HTTP {response.status_code}")
    rows = response.json()
    if not isinstance(rows, list) or len(rows) != 1 or not isinstance(rows[0], dict):
        raise SmokeError(f"worker job {job_id} was not found")
    status = rows[0].get("status")
    if status not in ("pending", "running", "done", "failed"):
        raise SmokeError(f"worker job {job_id} returned an invalid status")
    return status


def wait_for_lecture(
    client: httpx.Client,
    base_url: str,
    token: str,
    lecture_id: int,
    timeout_s: float,
    poll_s: float,
    sleep: Callable[[float], None] = time.sleep,
    *,
    worker_status: Callable[[], str] | None = None,
) -> None:
    """Poll for completion of the lecture and, when requested, its specific worker job."""
    headers = {"Authorization": f"Bearer {token}"}
    for _ in range(max(1, int(timeout_s / poll_s))):
        response = client.get(f"{base_url}/api/v1/lectures/{lecture_id}", headers=headers)
        if response.status_code != 200:
            raise SmokeError(f"lecture {lecture_id} returned HTTP {response.status_code}")
        status = response.json()["status"]
        if status == "failed":
            raise SmokeError(f"lecture {lecture_id} ended failed")
        job_status = worker_status() if worker_status is not None else "done"
        if job_status == "failed":
            raise SmokeError(f"worker job for lecture {lecture_id} ended failed")
        if status == job_status == "done":
            return
        sleep(poll_s)
    target = f"lecture {lecture_id}" if worker_status is None else f"lecture {lecture_id} and its worker job"
    raise SmokeError(f"{target} not done after {timeout_s:.0f} s (is the worker running?)")


def run(base_url: str, timeout_s: float, poll_s: float, *, require_upload: bool = False) -> None:
    if not base_url:
        raise SmokeError("Set --base-url to the API origin")
    values = {key: os.environ.get(key, "").strip() for key in LOGIN_ENV}
    missing = [key for key, value in values.items() if not value]
    if require_upload and missing:
        raise SmokeError(f"PDF upload check requires {', '.join(missing)}")
    with httpx.Client(timeout=60) as client:
        check_health(client, base_url)
        LOGGER.info("health: ok")
        if missing:
            LOGGER.warning("upload check skipped: set %s", ", ".join(missing))
            return
        supabase_url, anon_key = values["SUPABASE_URL"], values["SUPABASE_ANON_KEY"]
        token = sign_in(client, supabase_url, anon_key, values["SMOKE_EMAIL"], values["SMOKE_PASSWORD"])
        lecture_id, job_id = upload_pdf(client, base_url, token, int(values["SMOKE_COURSE_ID"]))
        LOGGER.info("uploaded lecture %d (worker job %d); waiting for the worker", lecture_id, job_id)
        worker_status = None
        if require_upload:
            worker_status = partial(
                read_job_status, client, supabase_url, anon_key, token, lecture_id=lecture_id, job_id=job_id
            )
        wait_for_lecture(client, base_url, token, lecture_id, timeout_s, poll_s, worker_status=worker_status)
        LOGGER.info("lecture %d: done", lecture_id)
        if require_upload:
            LOGGER.info("worker job %d: done", job_id)
        LOGGER.info("smoke test passed")


def main() -> None:
    formatter = argparse.RawDescriptionHelpFormatter
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=formatter)
    parser.add_argument("--base-url", required=True, help="API origin, e.g. https://api-staging.example.app")
    parser.add_argument("--require-upload", action="store_true", help="require a completed PDF upload")
    parser.add_argument("--timeout", type=float, default=600, help="seconds to wait for the worker")
    parser.add_argument("--poll", type=float, default=10, help="seconds between lecture status checks")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    try:
        run(args.base_url.strip().rstrip("/"), args.timeout, args.poll, require_upload=args.require_upload)
    except (SmokeError, httpx.HTTPError) as exc:
        LOGGER.error("smoke test failed: %s", exc)
        sys.exit(1)


if __name__ == "__main__":
    main()
