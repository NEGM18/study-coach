"""scripts/smoke_test.py against a fake API (httpx.MockTransport); no network."""

import httpx
import pytest

from scripts import smoke_test

BASE = "https://api.test"


def fake_api(statuses: list[str]) -> httpx.Client:
    """Healthy API whose lecture 7 walks through `statuses`, one per GET."""
    remaining = list(statuses)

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
        return httpx.Response(404)

    return httpx.Client(transport=httpx.MockTransport(handler))


def test_health_upload_and_wait_pass() -> None:
    client = fake_api(["pending", "processing", "done"])
    smoke_test.check_health(client, BASE)
    token = smoke_test.sign_in(client, BASE, "anon", "student@test", "pw")
    lecture_id = smoke_test.upload_pdf(client, BASE, token, course_id=1)
    sleeps: list[float] = []
    smoke_test.wait_for_lecture(client, BASE, token, lecture_id, timeout_s=30, poll_s=10, sleep=sleeps.append)
    assert lecture_id == 7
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


def test_minimal_pdf_has_a_valid_xref() -> None:
    pdf = smoke_test.minimal_pdf("hello")
    start = int(pdf.rsplit(b"startxref\n", 1)[1].split(b"\n", 1)[0])
    assert pdf[start:].startswith(b"xref")
    assert b"(hello) Tj" in pdf
