"""scripts/smoke_test.py against a fake API (httpx.MockTransport); no network."""

import sys

import httpx
import pytest

from scripts import smoke_test

BASE = "https://api.test"


def fake_api(statuses: list[str], *, worker_statuses: tuple[str, ...] = ()) -> httpx.Client:
    """Healthy API whose lecture 7 walks through `statuses`, one per GET."""
    remaining = list(statuses)
    remaining_job = list(worker_statuses)

    def handler(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        if path == "/api/v1/health":
            return httpx.Response(200, json={"status": "ok"})
        if path == "/auth/v1/token":
            assert request.headers["apikey"] == "anon"
            return httpx.Response(200, json={"access_token": "token"})
        assert request.headers["Authorization"] == "Bearer token"
        if path == "/api/v1/lectures" and request.method == "POST":
            assert request.url.params["source_type"] == "pdf"
            assert request.content.startswith(b"%PDF-1.4")
            return httpx.Response(202, json={"lecture_id": 7, "job_id": 1, "status": "pending"})
        if path == "/api/v1/lectures/7":
            return httpx.Response(200, json={"status": remaining.pop(0)})
        if path == "/rest/v1/jobs":
            assert request.headers["apikey"] == "anon"
            assert dict(request.url.params) == {"select": "status", "lecture_id": "eq.7", "job_id": "eq.1"}
            return httpx.Response(200, json=[{"status": remaining_job.pop(0)}])
        return httpx.Response(404)

    return httpx.Client(transport=httpx.MockTransport(handler))


def test_health_upload_and_wait_pass() -> None:
    client = fake_api(["pending", "processing", "done"])
    smoke_test.check_health(client, BASE)
    token = smoke_test.sign_in(client, BASE, "anon", "student@test", "pw")
    lecture_id, job_id = smoke_test.upload_pdf(client, BASE, token, course_id=1)
    sleeps: list[float] = []
    smoke_test.wait_for_lecture(client, BASE, token, lecture_id, timeout_s=30, poll_s=10, sleep=sleeps.append)
    assert lecture_id == 7
    assert job_id == 1
    assert sleeps == [10, 10]


def test_failed_or_slow_lecture_is_an_error() -> None:
    with pytest.raises(smoke_test.SmokeError, match="ended failed"):
        smoke_test.wait_for_lecture(fake_api(["failed"]), BASE, "token", 7, 30, 10, sleep=lambda _: None)
    with pytest.raises(smoke_test.SmokeError, match="not done"):
        smoke_test.wait_for_lecture(fake_api(["pending"] * 3), BASE, "token", 7, 30, 10, sleep=lambda _: None)


def test_unhealthy_api_is_an_error() -> None:
    client = httpx.Client(transport=httpx.MockTransport(lambda _: httpx.Response(503)))
    with pytest.raises(smoke_test.SmokeError, match="HTTP 503"):
        smoke_test.check_health(client, BASE)


@pytest.fixture
def upload_settings(monkeypatch: pytest.MonkeyPatch) -> None:
    for name, value in {
        "SUPABASE_URL": BASE,
        "SUPABASE_ANON_KEY": "anon",
        "SMOKE_EMAIL": "student@test",
        "SMOKE_PASSWORD": "test-password",
        "SMOKE_COURSE_ID": "1",
    }.items():
        monkeypatch.setenv(name, value)


def test_required_upload_exits_nonzero_when_settings_are_missing(
    upload_settings: None, monkeypatch: pytest.MonkeyPatch, caplog: pytest.LogCaptureFixture
) -> None:
    monkeypatch.delenv("SMOKE_EMAIL")
    monkeypatch.setenv("SMOKE_PASSWORD", "  ")
    monkeypatch.setattr(smoke_test, "check_health", lambda *_: pytest.fail("unexpected network access"))
    monkeypatch.setattr(sys, "argv", ["smoke_test", "--base-url", BASE, "--require-upload"])

    with pytest.raises(SystemExit) as error:
        smoke_test.main()

    assert error.value.code == 1
    assert "PDF upload check requires SMOKE_EMAIL, SMOKE_PASSWORD" in caplog.text


def test_legacy_health_only_check_can_still_run(
    upload_settings: None, monkeypatch: pytest.MonkeyPatch, caplog: pytest.LogCaptureFixture
) -> None:
    monkeypatch.delenv("SMOKE_EMAIL")
    client = fake_api([])
    monkeypatch.setattr(smoke_test.httpx, "Client", lambda **_: client)
    caplog.set_level("INFO")

    smoke_test.run(BASE, timeout_s=1, poll_s=1)

    assert "health: ok" in caplog.text
    assert "upload check skipped" in caplog.text
    assert "smoke test passed" not in caplog.text


def test_required_upload_waits_for_worker_job(
    upload_settings: None, monkeypatch: pytest.MonkeyPatch, caplog: pytest.LogCaptureFixture
) -> None:
    client = fake_api(["done", "done"], worker_statuses=("running", "done"))
    monkeypatch.setattr(smoke_test.httpx, "Client", lambda **_: client)
    caplog.set_level("INFO")

    smoke_test.run(BASE, timeout_s=1, poll_s=0.001, require_upload=True)

    assert "lecture 7: done" in caplog.text
    assert "worker job 1: done" in caplog.text


@pytest.mark.parametrize(
    ("status", "message"),
    [("failed", "worker job for lecture 7 ended failed"), ("running", "its worker job not done")],
)
def test_required_upload_fails_if_job_does_not_finish(
    upload_settings: None, monkeypatch: pytest.MonkeyPatch, status: str, message: str
) -> None:
    client = fake_api(["done"], worker_statuses=(status,))
    monkeypatch.setattr(smoke_test.httpx, "Client", lambda **_: client)

    with pytest.raises(smoke_test.SmokeError, match=message):
        smoke_test.run(BASE, timeout_s=0.001, poll_s=0.001, require_upload=True)


def test_minimal_pdf_has_a_valid_xref() -> None:
    pdf = smoke_test.minimal_pdf("hello")
    start = int(pdf.rsplit(b"startxref\n", 1)[1].split(b"\n", 1)[0])
    assert pdf[start:].startswith(b"xref")
    assert b"(hello) Tj" in pdf
