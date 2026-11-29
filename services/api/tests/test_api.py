"""Test the API against a fake Supabase service without network calls."""

import json
from collections.abc import Iterator
from dataclasses import replace

import httpx
import pytest
from fastapi.testclient import TestClient

from services.api.config import Settings
from services.api.main import create_app
from services.api.supabase import UPLOAD_CHUNK_BYTES

USER_ID = "12345678-1234-4234-9234-123456789abc"
AUTH = {"Authorization": "Bearer access-token"}
PREFIX = "/api/v1"
LECTURE_UPLOAD = f"{PREFIX}/lectures?course_id=1&title=Intro&source_type=pdf"
ATTEMPT = {"question_id": 1, "attempt_order": 1, "selected_index": 0}
LECTURE_RESULT = {"lecture_id": 1, "job_id": 2, "status": "pending"}
ATTEMPT_RESULT = {**ATTEMPT, "attempt_id": 3, "topic_id": 1, "is_correct": True, "job_id": 4}
CREATED_AT = "2026-11-29T12:00:00Z"


class SupabaseStub:
    def __init__(self) -> None:
        self.requests: list[httpx.Request] = []
        self.is_member = True
        self.has_lecture = True
        self.enqueue_status = 200

    def __call__(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        path = request.url.path
        if path == "/auth/v1/user":
            assert request.headers["apikey"] == "anon"
            if request.headers["Authorization"] != AUTH["Authorization"]:
                return httpx.Response(401)
            return httpx.Response(200, json={"id": USER_ID})

        if path.startswith(("/rest/v1/rpc/", "/storage/v1/object/")):
            assert request.headers["apikey"] == "server"
            if path == "/rest/v1/rpc/api_enqueue_lecture":
                return httpx.Response(self.enqueue_status, json=LECTURE_RESULT)
            if path == "/rest/v1/rpc/api_record_quiz_attempt":
                return httpx.Response(200, json=ATTEMPT_RESULT)
            if request.method == "POST" and path.startswith("/storage/v1/object/lectures/"):
                return httpx.Response(200, json={"Key": path.removeprefix("/storage/v1/object/")})
            if request.method == "DELETE" and path == "/storage/v1/object/lectures":
                return httpx.Response(200, json=[])
            raise AssertionError(f"Unexpected privileged request: {request.method} {path}")

        assert request.method == "GET"
        assert request.headers["apikey"] == "anon"
        assert request.headers["Authorization"] == AUTH["Authorization"]
        rows = {
            "/rest/v1/courses": [
                {"course_id": 1, "code": "INTRO", "name": "Intro", "name_ar": "", "description": ""}
            ],
            "/rest/v1/course_members": [{"course_id": 1, "user_id": USER_ID}] if self.is_member else [],
            "/rest/v1/course_topics": [{"topic_id": 1, "course_id": 1, "name": "Basics", "description": ""}],
            "/rest/v1/lectures": [
                {
                    "lecture_id": 1,
                    "course_id": 1,
                    "source_type": "pdf",
                    "title": "Intro",
                    "status": "pending",
                    "created_at": CREATED_AT,
                    "uploaded_by": USER_ID,
                    "storage_path": "private/object.pdf",
                }
            ]
            if self.has_lecture
            else [],
            "/rest/v1/topic_mastery": [
                {"topic_id": 1, "user_id": USER_ID, "mastery": 0.75, "updated_at": CREATED_AT}
            ],
        }
        return httpx.Response(200, json=rows[path])


@pytest.fixture
def upstream() -> SupabaseStub:
    return SupabaseStub()


@pytest.fixture
def settings() -> Settings:
    return Settings(
        supabase_url="https://example.supabase.co",
        anon_key="anon",
        service_role_key="server",
        lecture_bucket="lectures",
        max_upload_bytes=16,
    )


@pytest.fixture
def client(upstream: SupabaseStub, settings: Settings) -> Iterator[TestClient]:
    with TestClient(create_app(settings=settings, transport=httpx.MockTransport(upstream))) as api:
        yield api


def test_health_is_public(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
    assert upstream.requests == []


@pytest.mark.parametrize(
    ("path", "upstream_table", "field", "value"),
    [
        ("/courses", "courses", "code", "INTRO"),
        ("/courses/1/topics", "course_topics", "name", "Basics"),
        ("/mastery?course_id=1", "topic_mastery", "mastery", 0.75),
    ],
)
def test_list_routes_use_student_session(
    client: TestClient, upstream: SupabaseStub, path: str, upstream_table: str, field: str, value: str | float
) -> None:
    response = client.get(PREFIX + path, headers=AUTH)

    assert response.status_code == 200
    assert response.json()[0][field] == value
    assert upstream.requests[-1].url.path == f"/rest/v1/{upstream_table}"


def test_lecture_read_does_not_expose_storage_path(client: TestClient) -> None:
    response = client.get(f"{PREFIX}/lectures/1", headers=AUTH)

    assert response.status_code == 200
    assert response.json()["lecture_id"] == 1
    assert "storage_path" not in response.json()


def test_lecture_hidden_by_rls_returns_404(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.has_lecture = False

    assert client.get(f"{PREFIX}/lectures/1", headers=AUTH).status_code == 404


def test_upload_stores_bytes_then_enqueues_job(client: TestClient, upstream: SupabaseStub) -> None:
    file = b"%PDF-1.4"
    response = client.post(LECTURE_UPLOAD, content=file, headers={**AUTH, "Content-Type": "application/pdf"})

    assert response.status_code == 202
    assert response.json() == LECTURE_RESULT
    upload, enqueue = upstream.requests[-2:]
    assert upload.url.path.startswith("/storage/v1/object/lectures/")
    assert upload.content == file
    assert enqueue.url.path == "/rest/v1/rpc/api_enqueue_lecture"
    payload = json.loads(enqueue.content)
    assert payload["p_user_id"] == USER_ID
    assert payload["p_course_id"] == 1
    assert payload["p_source_type"] == "pdf"


def test_large_upload_is_forwarded_in_chunks(upstream: SupabaseStub, settings: Settings) -> None:
    block = b"x" * UPLOAD_CHUNK_BYTES
    file = block + b"end"
    chunk_sizes: list[int] = []

    class StorageTransport(httpx.MockTransport):
        async def handle_async_request(self, request: httpx.Request) -> httpx.Response:
            if request.url.path.startswith("/storage/v1/object/lectures/"):
                assert request.headers["Content-Length"] == str(len(file))
                assert "Transfer-Encoding" not in request.headers
                parts = [part async for part in request.stream]
                chunk_sizes.extend(map(len, parts))
                assert b"".join(parts) == file
                return httpx.Response(200)
            return await super().handle_async_request(request)

    app = create_app(replace(settings, max_upload_bytes=len(file)), StorageTransport(upstream))
    with TestClient(app) as client:
        response = client.post(
            LECTURE_UPLOAD,
            content=(part for part in (block, b"end")),
            headers={**AUTH, "Content-Type": "application/pdf"},
        )

    assert response.status_code == 202
    assert chunk_sizes == [UPLOAD_CHUNK_BYTES, 3]


def test_oversized_stream_without_content_length_is_not_uploaded(
    client: TestClient, upstream: SupabaseStub
) -> None:
    response = client.post(
        LECTURE_UPLOAD,
        content=(part for part in (b"%PDF-1.4", b"x" * 9)),
        headers={**AUTH, "Content-Type": "application/pdf"},
    )

    assert "Content-Length" not in response.request.headers
    assert response.status_code == 413
    assert all("/storage/" not in request.url.path for request in upstream.requests)


@pytest.mark.parametrize(("upstream_status", "api_status", "cleanup"), [(403, 403, True), (504, 503, False)])
def test_upload_cleanup_requires_definite_database_rejection(
    client: TestClient, upstream: SupabaseStub, upstream_status: int, api_status: int, cleanup: bool
) -> None:
    upstream.enqueue_status = upstream_status
    response = client.post(
        LECTURE_UPLOAD, content=b"%PDF-1.4", headers={**AUTH, "Content-Type": "application/pdf"}
    )
    assert response.status_code == api_status
    deletions = [r for r in upstream.requests if r.method == "DELETE"]
    assert bool(deletions) is cleanup
    if cleanup:
        payload = json.loads(
            next(r.content for r in upstream.requests if r.url.path.endswith("enqueue_lecture"))
        )
        assert json.loads(deletions[0].content) == {"prefixes": [payload["p_storage_path"]]}


def test_openapi_documents_routes_and_binary_upload(client: TestClient) -> None:
    paths = client.get("/openapi.json").json()["paths"]
    assert set(paths) == {
        f"{PREFIX}/health",
        f"{PREFIX}/courses",
        f"{PREFIX}/courses/{{course_id}}/topics",
        f"{PREFIX}/lectures",
        f"{PREFIX}/lectures/{{lecture_id}}",
        f"{PREFIX}/quiz-attempts",
        f"{PREFIX}/mastery",
    }
    assert "application/pdf" in paths[f"{PREFIX}/lectures"]["post"]["requestBody"]["content"]
    assert "security" not in paths[f"{PREFIX}/health"]["get"]
    assert paths[f"{PREFIX}/quiz-attempts"]["post"]["security"] == [{"HTTPBearer": []}]


def test_quiz_submission_uses_verified_student(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.post(f"{PREFIX}/quiz-attempts", headers=AUTH, json=ATTEMPT)

    assert response.status_code == 201
    assert response.json()["attempt_id"] == 3
    assert response.json()["is_correct"] is True
    assert response.json()["job_id"] == 4
    rpc = upstream.requests[-1]
    assert rpc.url.path == "/rest/v1/rpc/api_record_quiz_attempt"
    payload = json.loads(rpc.content)
    assert payload["p_user_id"] == USER_ID
    assert payload["p_question_id"] == ATTEMPT["question_id"]
    assert payload["p_selected_index"] == ATTEMPT["selected_index"]


@pytest.mark.parametrize(
    ("method", "path"),
    [
        ("GET", "/courses"),
        ("GET", "/courses/1/topics"),
        ("GET", "/lectures/1"),
        ("GET", "/mastery?course_id=1"),
        ("POST", "/lectures?course_id=1&source_type=pdf"),
        ("POST", "/quiz-attempts"),
    ],
)
def test_protected_routes_require_authentication(
    client: TestClient, upstream: SupabaseStub, method: str, path: str
) -> None:
    response = client.request(method, PREFIX + path)

    assert response.status_code == 401
    assert response.headers["WWW-Authenticate"] == "Bearer"
    assert upstream.requests == []


def test_invalid_token_stops_before_data_access(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/courses", headers={"Authorization": "Bearer invalid"})

    assert response.status_code == 401
    assert [r.url.path for r in upstream.requests] == ["/auth/v1/user"]


def test_invalid_quiz_attempt_returns_422(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.post(f"{PREFIX}/quiz-attempts", headers=AUTH, json={**ATTEMPT, "attempt_order": 0})

    assert response.status_code == 422
    assert all("/rpc/" not in r.url.path for r in upstream.requests)


@pytest.mark.parametrize(("member", "file", "status"), [(False, b"%PDF", 403), (True, b"x" * 17, 413)])
def test_unapproved_upload_never_reaches_storage(
    client: TestClient, upstream: SupabaseStub, member: bool, file: bytes, status: int
) -> None:
    upstream.is_member = member
    response = client.post(LECTURE_UPLOAD, headers={**AUTH, "Content-Type": "application/pdf"}, content=file)

    assert response.status_code == status
    assert all(not r.url.path.startswith(("/rest/v1/rpc/", "/storage/")) for r in upstream.requests)
