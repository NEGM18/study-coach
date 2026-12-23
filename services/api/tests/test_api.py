"""Test the API against a fake Supabase service without network calls."""

import hashlib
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
OTHER_USER_ID = "98765432-4321-4321-8321-cba987654321"
AUTH = {"Authorization": "Bearer access-token"}
PREFIX = "/api/v1"
LECTURE_UPLOAD = f"{PREFIX}/lectures?course_id=1&title=Intro&source_type=pdf"
READINESS = f"{PREFIX}/courses/1/readiness"
ATTEMPT = {"question_id": 1, "attempt_order": 1, "selected_index": 0}
LECTURE_RESULT = {"lecture_id": 1, "job_id": 2, "status": "pending"}
ATTEMPT_RESULT = {**ATTEMPT, "attempt_id": 3, "topic_id": 1, "is_correct": True, "job_id": 4}
CREATED_AT = "2026-11-29T12:00:00Z"
INVITE_CODE = "K7QM2XPA"
INVITE_ROW = {
    "invite_code": INVITE_CODE,
    "course_id": 1,
    "code": "INTRO",
    "name": "Intro",
    "name_ar": "مقدمة",
    "description": "",
    "expires_at": "2026-12-30T12:00:00Z",
    "student_count": 38,
    "lecture_count": 7,
}
INVITE_EXPIRES_AT = "2026-12-30T12:00:00Z"
EXPIRED_INVITE_CODE = "OLDC0DE9"


class SupabaseStub:
    def __init__(self) -> None:
        self.requests: list[httpx.Request] = []
        self.is_member = True
        self.has_lecture = True
        self.enqueue_status = 200
        self.shared_lecture: dict | None = None  # api_share_lecture's answer (a classmate's lecture)
        self.race_lecture: dict | None = (
            None  # api_enqueue_lecture_shared's answer when a classmate won a race
        )
        self.has_sharing = True  # False: migration 0014 is not applied
        self.init_plan_status = 200
        self.invite_status = 200
        self.course_topics: list[dict[str, object]] = [
            {"topic_id": 1, "course_id": 1, "name": "Basics", "description": ""}
        ]
        self.mastery_rows: list[dict[str, object]] = [
            {"topic_id": 1, "user_id": USER_ID, "mastery": 0.75, "updated_at": CREATED_AT}
        ]
        self.summary_rows = [
            {
                "lecture_id": 1,
                "points": [{"chunk_id": "l1_s001", "text": "A process can be ready to run."}],
                "updated_at": CREATED_AT,
            }
        ]
        self.question_rows = [
            {
                "question_id": 7,
                "topic_id": 1,
                "stem": "Which process can run?",
                "choices": ["Ready", "Blocked"],
                "answer_index": 0,
                "answer_agreement": 0.667,
            }
        ]
        self.flashcard_rows: list[dict[str, object]] = [
            {
                "card_id": 3,
                "position": 1,
                "front": "Which state can run next?",
                "back": "Ready.",
                "chunk_id": "c001",
                "topic_id": 1,
            }
        ]
        self.plan_rows = [
            {
                "user_id": USER_ID,
                "topic_id": 1,
                "position": 1,
                "action": "assess",
                "minutes": 10,
                "mastery": None,
                "updated_at": CREATED_AT,
            }
        ]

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
            if path in {"/rest/v1/rpc/api_share_lecture", "/rest/v1/rpc/api_enqueue_lecture_shared"}:
                if not self.has_sharing:
                    return httpx.Response(
                        404, json={"code": "PGRST202", "message": "Could not find the function"}
                    )
                if path.endswith("share_lecture"):
                    return httpx.Response(200, content=json.dumps(self.shared_lecture).encode())
                return httpx.Response(self.enqueue_status, json=self.race_lecture or LECTURE_RESULT)
            if path == "/rest/v1/rpc/api_record_quiz_attempt":
                return httpx.Response(200, json=ATTEMPT_RESULT)
            if path == "/rest/v1/rpc/api_init_study_plan":
                return httpx.Response(self.init_plan_status, json=4)
            if path == "/rest/v1/rpc/api_course_invite":
                if not self.is_member:
                    return httpx.Response(403, json={"code": "PT403"})
                return httpx.Response(
                    200, json={"course_id": 1, "code": INVITE_CODE, "expires_at": INVITE_EXPIRES_AT}
                )
            if path == "/rest/v1/rpc/api_invite_course":
                asked = json.loads(request.content)["p_code"].upper().replace("-", "")
                if asked == EXPIRED_INVITE_CODE:
                    return httpx.Response(410, json={"code": "PT410"})
                if asked != INVITE_CODE:
                    return httpx.Response(404, json={"code": "PT404"})
                return httpx.Response(self.invite_status, json=INVITE_ROW)
            if request.method == "POST" and path.startswith("/storage/v1/object/lectures/"):
                return httpx.Response(200, json={"Key": path.removeprefix("/storage/v1/object/")})
            if request.method == "DELETE" and path == "/storage/v1/object/lectures":
                return httpx.Response(200, json=[])
            raise AssertionError(f"Unexpected privileged request: {request.method} {path}")

        assert request.headers["apikey"] == "anon"
        assert request.headers["Authorization"] == AUTH["Authorization"]
        if request.method == "POST" and path == "/rest/v1/course_members":
            assert request.url.params["on_conflict"] == "course_id,user_id"
            self.is_member = True
            return httpx.Response(201)
        assert request.method == "GET"
        rows = {
            "/rest/v1/courses": [
                {
                    "course_id": 1,
                    "code": "INTRO",
                    "name": "Intro",
                    "name_ar": "",
                    "description": "",
                    "course_members": [{"user_id": USER_ID}] if self.is_member else [],
                }
            ]
            if request.url.params.get("course_id", "eq.1") == "eq.1"
            else [],
            "/rest/v1/course_members": [{"course_id": 1, "user_id": USER_ID, "role": "student"}]
            if self.is_member
            else [],
            "/rest/v1/course_topics": [
                row
                for row in self.course_topics
                if f"eq.{row['course_id']}" == request.url.params.get("course_id")
            ],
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
            "/rest/v1/lecture_chunks": [
                {
                    "chunk_id": "c001",
                    "text": "Intro",
                    "topic_id": 1,
                    "start_s": 0.0,
                    "end_s": 3.5,
                    "slide_no": None,
                    "topic_confidence": 0.9,
                }
            ],
            "/rest/v1/lecture_summaries": self.summary_rows if self.has_lecture else [],
            "/rest/v1/quiz_questions": self.question_rows,
            "/rest/v1/flashcards": self.flashcard_rows,
            "/rest/v1/topic_mastery": self.mastery_rows,
            "/rest/v1/study_plan_items": self.plan_rows,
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


def test_courses_say_which_ones_the_student_joined(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.is_member = False
    response = client.get(f"{PREFIX}/courses", headers=AUTH)

    assert response.status_code == 200
    assert response.json()[0]["is_member"] is False
    assert "course_members" not in response.json()[0]


@pytest.mark.parametrize("init_plan_status", [200, 404])
def test_join_course_adds_membership_and_first_plan(
    client: TestClient, upstream: SupabaseStub, init_plan_status: int
) -> None:
    upstream.is_member = False
    upstream.init_plan_status = init_plan_status

    response = client.post(f"{PREFIX}/courses/1/join", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {"course_id": 1, "role": "student"}
    calls = [(request.method, request.url.path) for request in upstream.requests]
    assert ("POST", "/rest/v1/course_members") in calls
    assert calls[-1] == ("POST", "/rest/v1/rpc/api_init_study_plan")
    joined = next(r for r in upstream.requests if r.url.path == "/rest/v1/course_members" and r.content)
    assert json.loads(joined.content) == {"course_id": 1, "user_id": USER_ID, "role": "student"}


def test_member_gets_the_course_invite_link(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/courses/1/invite", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {
        "course_id": 1,
        "code": INVITE_CODE,
        "url": f"studycoach://app/join/{INVITE_CODE}",
        "expires_at": INVITE_EXPIRES_AT,
    }
    rpc = next(r for r in upstream.requests if r.url.path == "/rest/v1/rpc/api_course_invite")
    assert json.loads(rpc.content) == {"p_user_id": USER_ID, "p_course_id": 1}


def test_invite_link_uses_the_configured_base(upstream: SupabaseStub, settings: Settings) -> None:
    configured = replace(settings, invite_link_base="https://coach.example.com/join")
    app = create_app(settings=configured, transport=httpx.MockTransport(upstream))
    with TestClient(app) as api:
        response = api.get(f"{PREFIX}/courses/1/invite", headers=AUTH)

    assert response.json()["url"] == f"https://coach.example.com/join/{INVITE_CODE}"


@pytest.mark.parametrize(
    "base", ["http://coach.example.com/join", "javascript:alert(1)", "https://a.b/join?x=1"]
)
def test_unsafe_invite_link_base_is_rejected(settings: Settings, base: str) -> None:
    with pytest.raises(ValueError, match="INVITE_LINK_BASE"):
        replace(settings, invite_link_base=base)


def test_non_member_cannot_get_an_invite(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.is_member = False

    response = client.get(f"{PREFIX}/courses/1/invite", headers=AUTH)

    assert response.status_code == 403


@pytest.mark.parametrize("code", [INVITE_CODE, INVITE_CODE.lower(), "K7QM-2XPA"])
def test_invite_preview_shows_the_course(client: TestClient, upstream: SupabaseStub, code: str) -> None:
    upstream.is_member = False

    response = client.get(f"{PREFIX}/invites/{code}", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {**INVITE_ROW, "is_member": False}


@pytest.mark.parametrize("path", ["", "/join"])
def test_expired_invite_returns_410(client: TestClient, path: str) -> None:
    method = client.post if path else client.get

    response = method(f"{PREFIX}/invites/{EXPIRED_INVITE_CODE}{path}", headers=AUTH)

    assert response.status_code == 410
    assert response.json()["detail"] == "Invite expired"


def test_unknown_invite_returns_404(client: TestClient) -> None:
    response = client.get(f"{PREFIX}/invites/NOPENOPE", headers=AUTH)

    assert response.status_code == 404
    assert response.json()["detail"] == "Invite not found"


@pytest.mark.parametrize("code", ["abc", "K7QM2XPA%2F..", "K7QM2XPA;drop", "A" * 17])
def test_malformed_invite_code_is_rejected_before_the_database(
    client: TestClient, upstream: SupabaseStub, code: str
) -> None:
    response = client.get(f"{PREFIX}/invites/{code}", headers=AUTH)

    assert response.status_code in {404, 422}
    assert not any(r.url.path.startswith("/rest/v1/rpc/") for r in upstream.requests)


def test_join_by_invite_adds_membership_and_first_plan(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.is_member = False

    response = client.post(f"{PREFIX}/invites/{INVITE_CODE}/join", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {"course_id": 1, "role": "student"}
    calls = [(request.method, request.url.path) for request in upstream.requests]
    assert ("POST", "/rest/v1/course_members") in calls
    assert calls[-1] == ("POST", "/rest/v1/rpc/api_init_study_plan")


def test_join_by_unknown_invite_adds_nothing(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.post(f"{PREFIX}/invites/NOPENOPE/join", headers=AUTH)

    assert response.status_code == 404
    assert not any(r.url.path == "/rest/v1/course_members" and r.method == "POST" for r in upstream.requests)


def test_join_unknown_course_returns_404(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.post(f"{PREFIX}/courses/999/join", headers=AUTH)

    assert response.status_code == 404


def test_readiness_reports_partial_coverage_from_the_verified_student(
    client: TestClient, upstream: SupabaseStub
) -> None:
    upstream.course_topics.extend([{"topic_id": 2, "course_id": 1}, {"topic_id": 3, "course_id": 1}])
    upstream.mastery_rows.extend(
        [
            {"topic_id": 2, "user_id": USER_ID, "mastery": 0.5},
            {"topic_id": 3, "user_id": OTHER_USER_ID, "mastery": 1.0},
        ]
    )

    response = client.get(f"{READINESS}?topic_ids=3&topic_ids=1&topic_ids=2&topic_ids=1", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {
        "score": 0.625,
        "coverage": pytest.approx(2 / 3),
        "assessed_topic_count": 2,
        "topic_count": 3,
    }
    assert [r.url.path for r in upstream.requests] == [
        "/auth/v1/user",
        "/rest/v1/course_members",
        "/rest/v1/course_topics",
        "/rest/v1/topic_mastery",
    ]
    membership, topics, mastery = (r.url.params for r in upstream.requests[1:])
    assert membership["course_id"] == "eq.1"
    assert membership["user_id"] == f"eq.{USER_ID}"
    assert topics["select"] == "topic_id"
    assert topics["course_id"] == "eq.1"
    assert topics["topic_id"] == mastery["topic_id"] == "in.(1,2,3)"
    assert mastery["select"] == "user_id,topic_id,mastery,course_topics!inner(course_id)"
    assert mastery["user_id"] == f"eq.{USER_ID}"
    assert mastery["course_topics.course_id"] == "eq.1"


def test_readiness_reports_null_without_mastery(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.mastery_rows.clear()

    response = client.get(f"{READINESS}?topic_ids=1", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == {"score": None, "coverage": 0.0, "assessed_topic_count": 0, "topic_count": 1}


def test_readiness_requires_course_membership(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.is_member = False

    response = client.get(f"{READINESS}?topic_ids=1", headers=AUTH)

    assert response.status_code == 403
    assert [r.url.path for r in upstream.requests] == ["/auth/v1/user", "/rest/v1/course_members"]


@pytest.mark.parametrize("topic_id", [2, 99], ids=["another-course", "unknown"])
def test_readiness_rejects_out_of_course_topics_before_reading_mastery(
    client: TestClient, upstream: SupabaseStub, topic_id: int
) -> None:
    upstream.course_topics.append({"topic_id": 2, "course_id": 2})

    response = client.get(f"{READINESS}?topic_ids=1&topic_ids={topic_id}", headers=AUTH)

    assert response.status_code == 422
    assert upstream.requests[-1].url.path == "/rest/v1/course_topics"
    assert all(r.url.path != "/rest/v1/topic_mastery" for r in upstream.requests)


@pytest.mark.parametrize(
    "topic_ids",
    [[], ["wrong"], ["1.5"], ["0"], ["2147483648"], ["1"] * 101],
    ids=["missing", "text", "fraction", "zero", "above-postgres-int", "too-many"],
)
def test_readiness_rejects_invalid_topic_parameters(
    client: TestClient, upstream: SupabaseStub, topic_ids: list[str]
) -> None:
    response = client.get(READINESS, headers=AUTH, params=[("topic_ids", topic_id) for topic_id in topic_ids])

    assert response.status_code == 422
    assert all(r.url.path == "/auth/v1/user" for r in upstream.requests)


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
    assert response.json() == {**LECTURE_RESULT, "is_shared": False, "is_own_upload": True}
    share, upload, enqueue = upstream.requests[-3:]
    assert share.url.path == "/rest/v1/rpc/api_share_lecture"
    assert upload.url.path.startswith("/storage/v1/object/lectures/")
    assert upload.content == file
    assert enqueue.url.path == "/rest/v1/rpc/api_enqueue_lecture_shared"
    payload = json.loads(enqueue.content)
    assert payload["p_user_id"] == USER_ID
    assert payload["p_course_id"] == 1
    assert payload["p_source_type"] == "pdf"
    assert payload["p_content_sha256"] == hashlib.sha256(file).hexdigest()
    assert json.loads(share.content)["p_content_sha256"] == payload["p_content_sha256"]


def test_upload_of_a_classmates_file_shares_their_lecture(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.shared_lecture = {
        "lecture_id": 9,
        "job_id": 4,
        "status": "done",
        "title": "Lecture 3",
        "is_shared": True,
        "is_own_upload": False,
    }
    response = client.post(
        LECTURE_UPLOAD, content=b"%PDF-1.4", headers={**AUTH, "Content-Type": "application/pdf"}
    )

    assert response.status_code == 202
    assert response.json() == {
        "lecture_id": 9,
        "job_id": 4,
        "status": "done",
        "is_shared": True,
        "is_own_upload": False,
    }
    paths = [r.url.path for r in upstream.requests]
    assert not any(p.startswith("/storage/") for p in paths), "a shared file is never stored again"
    assert not any("enqueue" in p for p in paths), "and never processed again"


def test_upload_that_loses_a_race_removes_its_copy(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.race_lecture = {
        "lecture_id": 9,
        "job_id": 4,
        "status": "processing",
        "is_shared": True,
        "is_own_upload": False,
    }
    response = client.post(
        LECTURE_UPLOAD, content=b"%PDF-1.4", headers={**AUTH, "Content-Type": "application/pdf"}
    )

    assert response.status_code == 202
    assert response.json()["lecture_id"] == 9
    assert response.json()["is_shared"] is True
    stored = next(r for r in upstream.requests if r.method == "POST" and r.url.path.startswith("/storage/"))
    deletion = next(r for r in upstream.requests if r.method == "DELETE")
    assert json.loads(deletion.content) == {
        "prefixes": [stored.url.path.removeprefix("/storage/v1/object/lectures/")]
    }


def test_upload_works_before_the_sharing_migration(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.has_sharing = False
    response = client.post(
        LECTURE_UPLOAD, content=b"%PDF-1.4", headers={**AUTH, "Content-Type": "application/pdf"}
    )

    assert response.status_code == 202
    assert response.json()["is_shared"] is False
    assert upstream.requests[-1].url.path == "/rest/v1/rpc/api_enqueue_lecture"


def test_lecture_says_whether_a_classmate_uploaded_it(client: TestClient, upstream: SupabaseStub) -> None:
    assert client.get(f"{PREFIX}/lectures/1", headers=AUTH).json()["shared_by_classmate"] is False
    listed = client.get(f"{PREFIX}/lectures", params={"course_id": 1}, headers=AUTH).json()
    assert [row["shared_by_classmate"] for row in listed] == [False]
    assert all("uploaded_by" not in row for row in listed)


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
        payload = json.loads(next(r.content for r in upstream.requests if "enqueue_lecture" in r.url.path))
        assert json.loads(deletions[0].content) == {"prefixes": [payload["p_storage_path"]]}


def test_openapi_documents_routes_and_binary_upload(client: TestClient) -> None:
    paths = client.get("/openapi.json").json()["paths"]
    assert set(paths) == {
        f"{PREFIX}/health",
        f"{PREFIX}/courses",
        f"{PREFIX}/courses/{{course_id}}/topics",
        f"{PREFIX}/courses/{{course_id}}/invite",
        f"{PREFIX}/invites/{{code}}",
        f"{PREFIX}/invites/{{code}}/join",
        f"{PREFIX}/courses/{{course_id}}/join",
        f"{PREFIX}/courses/{{course_id}}/readiness",
        f"{PREFIX}/lectures",
        f"{PREFIX}/lectures/{{lecture_id}}",
        f"{PREFIX}/lectures/{{lecture_id}}/chunks",
        f"{PREFIX}/lectures/{{lecture_id}}/summary",
        f"{PREFIX}/lectures/{{lecture_id}}/questions",
        f"{PREFIX}/lectures/{{lecture_id}}/flashcards",
        f"{PREFIX}/quiz-attempts",
        f"{PREFIX}/mastery",
        f"{PREFIX}/study-plan",
    }
    assert "application/pdf" in paths[f"{PREFIX}/lectures"]["post"]["requestBody"]["content"]
    assert "security" not in paths[f"{PREFIX}/health"]["get"]
    assert paths[f"{PREFIX}/quiz-attempts"]["post"]["security"] == [{"HTTPBearer": []}]
    readiness = paths[f"{PREFIX}/courses/{{course_id}}/readiness"]["get"]
    topic_ids = next(parameter for parameter in readiness["parameters"] if parameter["name"] == "topic_ids")
    assert topic_ids["required"] and topic_ids["in"] == "query" and topic_ids["schema"]["type"] == "array"
    assert readiness["security"] == [{"HTTPBearer": []}]


def test_lecture_summary_returns_cited_points(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/lectures/1/summary", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == upstream.summary_rows[0]
    query = upstream.requests[-1]
    assert query.url.path == "/rest/v1/lecture_summaries"
    assert query.url.params["lecture_id"] == "eq.1"


def test_lecture_questions_return_choices_without_answers(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/lectures/1/questions", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == [
        {
            "question_id": 7,
            "topic_id": 1,
            "stem": "Which process can run?",
            "choices": ["Ready", "Blocked"],
            "answer_agreement": 0.667,
        }
    ]
    query = upstream.requests[-1]
    assert query.url.path == "/rest/v1/quiz_questions"
    assert query.url.params["lecture_id"] == "eq.1"
    assert query.url.params["course_id"] == "eq.1"
    assert query.url.params["order"] == "question_id"
    assert query.url.params["select"] == "question_id,topic_id,stem,choices,answer_agreement"


def test_lecture_flashcards_come_with_their_source_time(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/lectures/1/flashcards", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == [
        {
            "card_id": 3,
            "position": 1,
            "front": "Which state can run next?",
            "back": "Ready.",
            "chunk_id": "c001",
            "topic_id": 1,
            "start_s": 0.0,
            "slide_no": None,
        }
    ]
    cards = next(r for r in upstream.requests if r.url.path == "/rest/v1/flashcards")
    assert cards.url.params["lecture_id"] == "eq.1"
    assert cards.url.params["course_id"] == "eq.1"
    assert cards.url.params["order"] == "position"


def test_lecture_without_generated_content(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.summary_rows.clear()
    upstream.question_rows.clear()
    upstream.flashcard_rows.clear()

    assert client.get(f"{PREFIX}/lectures/1/summary", headers=AUTH).status_code == 404
    response = client.get(f"{PREFIX}/lectures/1/questions", headers=AUTH)
    assert response.status_code == 200
    assert response.json() == []
    response = client.get(f"{PREFIX}/lectures/1/flashcards", headers=AUTH)
    assert response.status_code == 200
    assert response.json() == []
    assert not any(request.url.path == "/rest/v1/lecture_chunks" for request in upstream.requests)


@pytest.mark.parametrize("resource", ["summary", "questions", "flashcards"])
def test_lecture_content_hides_inaccessible_lecture(
    client: TestClient, upstream: SupabaseStub, resource: str
) -> None:
    upstream.has_lecture = False

    response = client.get(f"{PREFIX}/lectures/1/{resource}", headers=AUTH)

    assert response.status_code == 404
    assert not any(
        request.url.path in {"/rest/v1/quiz_questions", "/rest/v1/flashcards"}
        for request in upstream.requests
    )


@pytest.mark.parametrize("resource", ["summary", "questions", "flashcards"])
@pytest.mark.parametrize("lecture_id", ["0", "2147483648", "invalid"])
def test_lecture_content_rejects_invalid_ids(
    client: TestClient, upstream: SupabaseStub, resource: str, lecture_id: str
) -> None:
    response = client.get(f"{PREFIX}/lectures/{lecture_id}/{resource}", headers=AUTH)

    assert response.status_code == 422
    assert all(not request.url.path.startswith("/rest/") for request in upstream.requests)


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


def test_study_plan_returns_ordered_course_items(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/study-plan?course_id=1", headers=AUTH)

    assert response.status_code == 200
    assert response.json() == [{k: v for k, v in upstream.plan_rows[0].items() if k != "user_id"}]
    query = upstream.requests[-1]
    assert query.url.path == "/rest/v1/study_plan_items"
    assert query.url.params["user_id"] == f"eq.{USER_ID}"
    assert query.url.params["course_topics.course_id"] == "eq.1"
    assert query.url.params["order"] == "position,topic_id"


def test_study_plan_requires_course_membership(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.is_member = False
    response = client.get(f"{PREFIX}/study-plan?course_id=1", headers=AUTH)

    assert response.status_code == 403
    assert upstream.requests[-1].url.path == "/rest/v1/course_members"


def test_study_plan_rejects_invalid_course_id(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/study-plan?course_id=0", headers=AUTH)

    assert response.status_code == 422
    assert [request.url.path for request in upstream.requests] == ["/auth/v1/user"]


@pytest.mark.parametrize(
    ("method", "path"),
    [
        ("GET", "/courses"),
        ("GET", "/courses/1/topics"),
        ("POST", "/courses/1/join"),
        ("GET", "/courses/1/invite"),
        ("GET", "/invites/K7QM2XPA"),
        ("POST", "/invites/K7QM2XPA/join"),
        ("GET", "/courses/1/readiness?topic_ids=1"),
        ("GET", "/lectures/1"),
        ("GET", "/lectures/1/summary"),
        ("GET", "/lectures/1/questions"),
        ("GET", "/mastery?course_id=1"),
        ("GET", "/study-plan?course_id=1"),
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


@pytest.mark.parametrize("url", [f"{PREFIX}/courses", f"{READINESS}?topic_ids=1"])
def test_invalid_token_stops_before_data_access(client: TestClient, upstream: SupabaseStub, url: str) -> None:
    response = client.get(url, headers={"Authorization": "Bearer invalid"})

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


def test_chunk_scope_and_output(client: TestClient, upstream: SupabaseStub) -> None:
    result = client.get(f"{PREFIX}/lectures/1/chunks", headers=AUTH)
    assert result.status_code == 200
    assert result.json() == [
        {"chunk_id": "c001", "text": "Intro", "topic_id": 1, "start_s": 0.0, "end_s": 3.5, "slide_no": None}
    ]
    params = upstream.requests[-1].url.params
    assert params["lecture_id"] == "eq.1"
    assert params["course_id"] == "eq.1"
    assert params["order"].endswith("chunk_id")


def test_list_lectures_for_course(client: TestClient, upstream: SupabaseStub) -> None:
    response = client.get(f"{PREFIX}/lectures?course_id=1", headers=AUTH)
    assert response.status_code == 200
    assert response.json()[0]["lecture_id"] == 1
    assert "storage_path" not in response.json()[0]
    assert upstream.requests[-1].url.params["course_id"] == "eq.1"


@pytest.mark.parametrize("route", ["/lectures/1/chunks", "/lectures?course_id=1"])
def test_lecture_member_access(client: TestClient, upstream: SupabaseStub, route: str) -> None:
    assert client.get(PREFIX + route).status_code == 401
    upstream.is_member = False
    assert client.get(PREFIX + route, headers=AUTH).status_code == 403
    assert upstream.requests[-1].url.path == "/rest/v1/course_members"


def test_missing_lecture_has_no_chunks(client: TestClient, upstream: SupabaseStub) -> None:
    upstream.has_lecture = False
    assert client.get(f"{PREFIX}/lectures/42/chunks", headers=AUTH).status_code == 404
    assert upstream.requests[-1].url.path == "/rest/v1/lectures"
