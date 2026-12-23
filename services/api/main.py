"""Study Coach's authenticated /api/v1 HTTP API."""

from asyncio import to_thread
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
from hashlib import sha256
from tempfile import TemporaryFile
from typing import Annotated, BinaryIO, Protocol
from uuid import uuid4

import httpx
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Path, Query, Request, Security
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import Field

from ml_core.knowledge.readiness import calculate_exam_readiness
from ml_core.schemas import LectureSummaryRow, TopicMastery
from services.api.config import Settings
from services.api.schemas import (
    Course,
    CourseInvite,
    CourseMembership,
    ExamReadinessResult,
    Health,
    InviteCourse,
    Lecture,
    LectureChunk,
    LectureFlashcard,
    Mastery,
    QueuedLecture,
    QuizAttemptRequest,
    QuizAttemptResult,
    QuizQuestion,
    SourceType,
    StudyPlanActivity,
    Topic,
)
from services.api.supabase import RPC_ERRORS, Supabase, unauthorized

router = APIRouter(prefix="/api/v1")
bearer = HTTPBearer(auto_error=False)
UPLOAD_TYPES = {
    "pdf": {"application/pdf": "pdf"},
    "slides": {
        "application/vnd.ms-powerpoint": "ppt",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation": "pptx",
    },
    "audio": {
        "audio/aac": "aac",
        "audio/flac": "flac",
        "audio/mp4": "m4a",
        "audio/mpeg": "mp3",
        "audio/wav": "wav",
    },
}
UPLOAD_CONTENT = {
    media_type: {"schema": {"type": "string", "format": "binary"}}
    for formats in UPLOAD_TYPES.values()
    for media_type in formats
}
DB_ID_MAX = 2_147_483_647
# Invite codes are 8 characters; also accept them typed with spaces or a dash.
InviteCode = Annotated[str, Path(min_length=4, max_length=16, pattern=r"^[A-Za-z0-9 -]+$")]


@dataclass(frozen=True)
class Caller:
    backend: Supabase
    user_id: str
    bearer_token: str = field(repr=False)

    async def require_membership(self, course_id: int) -> None:
        rows = await self.backend.select(
            "course_members",
            self.bearer_token,
            select="course_id",
            course_id=f"eq.{course_id}",
            user_id=f"eq.{self.user_id}",
            limit="1",
        )
        if not rows:
            raise HTTPException(403, "Course membership required")


async def authenticate(
    request: Request,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Security(bearer)],
) -> Caller:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise unauthorized()
    backend: Supabase | None = request.app.state.supabase
    if backend is None:
        raise HTTPException(503, "Backend is not configured")
    token = credentials.credentials
    return Caller(backend, await backend.verify_user(token), token)


User = Annotated[Caller, Depends(authenticate)]
CourseQuery = Annotated[int, Query(gt=0, le=DB_ID_MAX)]
LecturePath = Annotated[int, Path(gt=0, le=DB_ID_MAX)]
ReadinessTopics = Annotated[
    list[Annotated[int, Field(gt=0, le=DB_ID_MAX)]], Query(min_length=1, max_length=100)
]


@router.get("/health")
async def health() -> Health:
    return Health(status="ok")


@router.get("/courses", response_model=list[Course])
async def courses(user: User) -> list[dict]:
    rows = await user.backend.select(
        "courses",
        user.bearer_token,
        select="course_id,code,name,name_ar,description,course_members(user_id)",
        order="course_id",
    )
    # Row-level security returns only the caller's own membership rows.
    return [{**row, "is_member": bool(row.pop("course_members", None))} for row in rows]


@router.post("/courses/{course_id}/join", response_model=CourseMembership)
async def join_course(course_id: Annotated[int, Path(gt=0, le=DB_ID_MAX)], user: User) -> dict:
    found = await user.backend.select(
        "courses", user.bearer_token, select="course_id", course_id=f"eq.{course_id}", limit="1"
    )
    if not found:
        raise HTTPException(404, "Course not found")
    return await add_membership(course_id, user)


async def add_membership(course_id: int, user: Caller) -> dict:
    await user.backend.insert_ignore_duplicates(
        "course_members",
        user.bearer_token,
        {"course_id": course_id, "user_id": user.user_id, "role": "student"},
        on_conflict="course_id,user_id",
    )
    rows = await user.backend.select(
        "course_members",
        user.bearer_token,
        select="course_id,role",
        course_id=f"eq.{course_id}",
        user_id=f"eq.{user.user_id}",
        limit="1",
    )
    if not rows:
        raise HTTPException(503, "Backend temporarily unavailable")
    # A first plan ("assess every topic") so the plan screen isn't empty.
    await user.backend.try_rpc("api_init_study_plan", {"p_user_id": user.user_id, "p_course_id": course_id})
    return rows[0]


@router.get("/courses/{course_id}/invite", response_model=CourseInvite)
async def course_invite(course_id: Annotated[int, Path(gt=0, le=DB_ID_MAX)], user: User) -> dict:
    """The course's invite code and link for a member to share; made on first use."""
    invite = await user.backend.rpc(
        "api_course_invite", {"p_user_id": user.user_id, "p_course_id": course_id}
    )
    code = invite.get("code")
    if not isinstance(code, str):
        raise HTTPException(502, "Invalid response from backend")
    base = user.backend.settings.invite_link_base
    # expires_at is missing until migration 0023 is applied.
    return {
        "course_id": course_id,
        "code": code,
        "url": f"{base}/{code}",
        "expires_at": invite.get("expires_at"),
    }


async def invite_course_row(code: str, user: Caller) -> dict:
    try:
        return await user.backend.rpc("api_invite_course", {"p_code": code})
    except HTTPException as error:
        if error.status_code == 404:
            raise HTTPException(404, "Invite not found") from None
        raise


@router.get("/invites/{code}", response_model=InviteCourse)
async def invite_preview(code: InviteCode, user: User) -> dict:
    """Which course an invite opens, so the app can ask "join this course?"."""
    row = await invite_course_row(code, user)
    members = await user.backend.select(
        "course_members",
        user.bearer_token,
        select="course_id",
        course_id=f"eq.{row['course_id']}",
        user_id=f"eq.{user.user_id}",
        limit="1",
    )
    return {**row, "is_member": bool(members)}


@router.post("/invites/{code}/join", response_model=CourseMembership)
async def join_by_invite(code: InviteCode, user: User) -> dict:
    row = await invite_course_row(code, user)
    return await add_membership(int(row["course_id"]), user)


@router.get("/courses/{course_id}/topics", response_model=list[Topic])
async def topics(course_id: Annotated[int, Path(gt=0, le=DB_ID_MAX)], user: User) -> list[dict]:
    await user.require_membership(course_id)
    return await user.backend.select(
        "course_topics",
        user.bearer_token,
        select="topic_id,course_id,name,description",
        course_id=f"eq.{course_id}",
        order="topic_id",
    )


@router.get("/courses/{course_id}/readiness")
async def exam_readiness(
    course_id: Annotated[int, Path(gt=0, le=DB_ID_MAX)], topic_ids: ReadinessTopics, user: User
) -> ExamReadinessResult:
    await user.require_membership(course_id)
    requested_topics = set(topic_ids)
    topic_filter = "in.(" + ",".join(map(str, sorted(requested_topics))) + ")"
    course_topics = await user.backend.select(
        "course_topics",
        user.bearer_token,
        select="topic_id",
        course_id=f"eq.{course_id}",
        topic_id=topic_filter,
    )
    if requested_topics - {row["topic_id"] for row in course_topics}:
        raise HTTPException(422, "All readiness topics must belong to the requested course")

    mastery_rows = await user.backend.select(
        "topic_mastery",
        user.bearer_token,
        select="user_id,topic_id,mastery,course_topics!inner(course_id)",
        user_id=f"eq.{user.user_id}",
        topic_id=topic_filter,
        **{"course_topics.course_id": f"eq.{course_id}"},
    )
    try:
        records = (
            TopicMastery(user_id=row["user_id"], topic_id=row["topic_id"], mastery=row["mastery"])
            for row in mastery_rows
        )
        readiness = calculate_exam_readiness(requested_topics, records, user_id=user.user_id)
    except (KeyError, TypeError, ValueError) as exc:
        raise HTTPException(502, "Invalid response from backend") from exc
    return ExamReadinessResult(
        score=readiness.score,
        coverage=readiness.coverage,
        assessed_topic_count=readiness.assessed_topic_count,
        topic_count=readiness.topic_count,
    )


class Digest(Protocol):
    def update(self, data: bytes, /) -> None: ...


async def read_upload(request: Request, body: BinaryIO, limit: int, digest: "Digest | None" = None) -> int:
    length = request.headers.get("content-length")
    if length is not None:
        try:
            size = int(length)
        except ValueError:
            raise HTTPException(422, "Invalid content length") from None
        if size < 0:
            raise HTTPException(422, "Invalid content length")
        if size > limit:
            raise HTTPException(413, "Lecture exceeds the upload limit")
    received = 0
    async for chunk in request.stream():
        received += len(chunk)
        if received > limit:
            raise HTTPException(413, "Lecture exceeds the upload limit")
        if chunk:
            await to_thread(body.write, chunk)
            if digest is not None:
                digest.update(chunk)
    if received == 0:
        raise HTTPException(422, "Lecture content is required")
    await to_thread(body.seek, 0)
    return received


@router.post(
    "/lectures",
    response_model=QueuedLecture,
    status_code=202,
    openapi_extra={"requestBody": {"required": True, "content": UPLOAD_CONTENT}},
)
async def upload_lecture(
    request: Request,
    user: User,
    course_id: CourseQuery,
    title: Annotated[str, Query(min_length=1, max_length=200)],
    source_type: SourceType,
) -> dict:
    title = title.strip()
    if not title:
        raise HTTPException(422, "Lecture title is required")
    await user.require_membership(course_id)
    media = request.headers.get("content-type", "").split(";", 1)[0].strip().lower()
    extension = UPLOAD_TYPES[source_type].get(media)
    if extension is None:
        raise HTTPException(415, "Unsupported content type for this lecture source")
    arguments = {"p_user_id": user.user_id, "p_course_id": course_id, "p_source_type": source_type}
    path = f"{course_id}/{uuid4().hex}.{extension}"
    with TemporaryFile() as body:
        digest = sha256()
        size = await read_upload(request, body, user.backend.settings.max_upload_bytes, digest)
        content_sha256 = digest.hexdigest()
        # A classmate already uploaded this exact file: share their lecture, store and process nothing.
        shared = await user.backend.share_lecture({**arguments, "p_content_sha256": content_sha256})
        if shared is not None:
            return shared
        await user.backend.upload(path, body, size, media)
    arguments |= {"p_title": title, "p_storage_path": path}
    try:
        queued = await enqueue_lecture(user.backend, arguments, content_sha256)
    except HTTPException as exc:
        # Only roll back Storage after a definite database rejection.
        if exc.status_code in RPC_ERRORS:
            await user.backend.remove_upload(path)
        raise
    if queued.get("is_shared"):
        # A classmate's upload of the same file landed first: drop this copy and follow theirs.
        await user.backend.remove_upload(path)
    return queued


async def enqueue_lecture(backend: Supabase, arguments: dict, content_sha256: str) -> dict:
    """Store a new lecture and its job, or get a classmate's that won a race for the same file."""
    try:
        return await backend.rpc(
            "api_enqueue_lecture_shared", {**arguments, "p_content_sha256": content_sha256}
        )
    except HTTPException as exc:
        # 404 only means the function is missing (migration 0014 not applied): enqueue the old way.
        if exc.status_code != 404:
            raise
    return await backend.rpc("api_enqueue_lecture", arguments)


@router.get("/lectures/{lecture_id}", response_model=Lecture)
async def lecture(lecture_id: LecturePath, user: User) -> dict:
    rows = await user.backend.select(
        "lectures",
        user.bearer_token,
        select="lecture_id,course_id,title,source_type,status,created_at,uploaded_by",
        lecture_id=f"eq.{lecture_id}",
        limit="1",
    )
    if not rows:
        raise HTTPException(404, "Lecture not found")
    return for_student(rows[0], user.user_id)


@router.get("/lectures", response_model=list[Lecture])
async def course_lectures(course_id: CourseQuery, user: User) -> list[dict]:
    await user.require_membership(course_id)
    rows = await user.backend.select(
        "lectures",
        user.bearer_token,
        select="lecture_id,course_id,title,source_type,status,created_at,uploaded_by",
        course_id=f"eq.{course_id}",
        order="created_at.desc,lecture_id.desc",
    )
    return [for_student(row, user.user_id) for row in rows]


def for_student(row: dict, user_id: str) -> dict:
    """A lecture row without who uploaded it, only whether a classmate did (its content is shared)."""
    lecture = {key: value for key, value in row.items() if key != "uploaded_by"}
    if "uploaded_by" in row:
        lecture["shared_by_classmate"] = row["uploaded_by"] != user_id
    return lecture


@router.get("/lectures/{lecture_id}/chunks", response_model=list[LectureChunk])
async def lecture_chunks(lecture_id: LecturePath, user: User) -> list[dict]:
    visible = await lecture(lecture_id, user)
    course_id = visible["course_id"]
    await user.require_membership(course_id)
    return await user.backend.select(
        "lecture_chunks",
        user.bearer_token,
        select="chunk_id,text,topic_id,start_s,end_s,slide_no",
        lecture_id=f"eq.{lecture_id}",
        course_id=f"eq.{course_id}",
        order="slide_no.asc.nullslast,start_s.asc.nullslast,chunk_id",
    )


@router.get("/lectures/{lecture_id}/summary", response_model=LectureSummaryRow)
async def lecture_summary(lecture_id: LecturePath, user: User) -> dict:
    rows = await user.backend.select(
        "lecture_summaries",
        user.bearer_token,
        select="lecture_id,points,updated_at",
        lecture_id=f"eq.{lecture_id}",
        limit="1",
    )
    if not rows:
        raise HTTPException(404, "Lecture summary not found")
    return rows[0]


@router.get("/lectures/{lecture_id}/questions", response_model=list[QuizQuestion])
async def lecture_questions(lecture_id: LecturePath, user: User) -> list[dict]:
    visible_lecture = await lecture(lecture_id, user)
    return await user.backend.select(
        "quiz_questions",
        user.bearer_token,
        select="question_id,topic_id,stem,choices,answer_agreement",
        lecture_id=f"eq.{lecture_id}",
        course_id=f"eq.{visible_lecture['course_id']}",
        order="question_id",
    )


@router.get("/lectures/{lecture_id}/flashcards", response_model=list[LectureFlashcard])
async def lecture_flashcards(lecture_id: LecturePath, user: User) -> list[dict]:
    """The lecture's generated cards in order, with the time or slide each answer comes from."""
    visible_lecture = await lecture(lecture_id, user)
    cards = await user.backend.select(
        "flashcards",
        user.bearer_token,
        select="card_id,position,front,back,chunk_id,topic_id",
        lecture_id=f"eq.{lecture_id}",
        course_id=f"eq.{visible_lecture['course_id']}",
        order="position",
    )
    if not cards:
        return []
    chunks = await user.backend.select(
        "lecture_chunks",
        user.bearer_token,
        select="chunk_id,start_s,slide_no",
        lecture_id=f"eq.{lecture_id}",
        course_id=f"eq.{visible_lecture['course_id']}",
    )
    sources = {row["chunk_id"]: row for row in chunks}
    return [{**card, **_card_source(sources.get(card.get("chunk_id") or ""))} for card in cards]


def _card_source(chunk: dict | None) -> dict[str, object]:
    return {
        "start_s": chunk.get("start_s") if chunk else None,
        "slide_no": chunk.get("slide_no") if chunk else None,
    }


@router.post("/quiz-attempts", response_model=QuizAttemptResult, status_code=201)
async def record_attempt(attempt: QuizAttemptRequest, user: User) -> dict:
    arguments = {f"p_{name}": value for name, value in attempt.model_dump().items()}
    return await user.backend.rpc("api_record_quiz_attempt", {"p_user_id": user.user_id, **arguments})


@router.get("/mastery", response_model=list[Mastery])
async def mastery(course_id: CourseQuery, user: User) -> list[dict]:
    await user.require_membership(course_id)
    return await user.backend.select(
        "topic_mastery",
        user.bearer_token,
        select="topic_id,mastery,updated_at,course_topics!inner(course_id)",
        user_id=f"eq.{user.user_id}",
        order="topic_id",
        **{"course_topics.course_id": f"eq.{course_id}"},
    )


@router.get("/study-plan", response_model=list[StudyPlanActivity])
async def study_plan(course_id: CourseQuery, user: User) -> list[dict]:
    await user.require_membership(course_id)
    return await user.backend.select(
        "study_plan_items",
        user.bearer_token,
        select="topic_id,position,action,minutes,mastery,updated_at,course_topics!inner(course_id)",
        user_id=f"eq.{user.user_id}",
        order="position,topic_id",
        **{"course_topics.course_id": f"eq.{course_id}"},
    )


def create_app(
    settings: Settings | None = None, transport: httpx.AsyncBaseTransport | None = None
) -> FastAPI:
    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        config = settings or Settings.from_env()
        app.state.supabase = None
        if config is None:
            yield
            return
        async with httpx.AsyncClient(
            base_url=config.supabase_url, transport=transport, timeout=30.0
        ) as client:
            app.state.supabase = Supabase(config, client)
            yield

    app = FastAPI(title="Study Coach API", version="1.0", lifespan=lifespan)
    app.include_router(router)
    return app


app = create_app()
