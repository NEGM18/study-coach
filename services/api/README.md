# Study Coach API

The API verifies a Supabase access token on each `/api/v1` request except
`GET /api/v1/health`. Configure the process using the Supabase settings in
`.env.example`. For live requests, use the dev Supabase project, apply the
`db/migrations/` files in order, and create a
private Storage bucket matching `SUPABASE_LECTURE_BUCKET`.

From the repository root, use the `api` extra to start the server. Add the
`dev` extra for pytest.

```sh
uv run --locked --python 3.12 --extra api uvicorn services.api.main:app
uv run --locked --python 3.12 --extra api --extra dev python -m pytest services/api/tests
```

If you keep the dev settings in a local `.env` file, add `--env-file .env`
before `uvicorn` in the server command.

Open `/docs` for the OpenAPI UI. To upload a lecture, send the file as the raw
request body to `POST /api/v1/lectures`. Set its MIME type as `Content-Type` and
pass `course_id`, `title`, and `source_type` in the query string. Supported
formats are listed in OpenAPI. The API responds with the queued lecture and job
IDs. The worker handles content processing.

The default upload limit is 50 MB (50,000,000 bytes), the Supabase Free cap for
one upload, which fits about an hour of m4a lecture audio. On a paid project, set
`MAX_LECTURE_UPLOAD_BYTES` to a larger limit in bytes, for example `104857600`
for 100 MiB, and give the bucket the same limit. The API stages each
request on temporary disk, checks the limit before forwarding, and uploads it
to Storage in chunks. Size staging's temporary disk for the limit and expected
concurrent uploads.

`POST /api/v1/quiz-attempts` accepts the question ID and the zero-based
`selected_index`, plus the attempt order and optional timing, attempt and hint
counts. The database grades the answer and queues a mastery job in the same
transaction as the attempt.

`GET /api/v1/courses` adds `is_member` to each course for the caller.
`POST /api/v1/courses/{course_id}/join` makes the caller a student of the course (safe to repeat) and,
where the database has `api_init_study_plan`, creates a first "assess every topic" study plan.

Class invites (migration `0010_course_invites.sql`): `GET /api/v1/courses/{course_id}/invite` gives a
member the course's 8-character invite `code` (made on first use) and a `url` to share, built from
`INVITE_LINK_BASE` (default `studycoach://app/join`, so `studycoach://app/join/<code>`).
`GET /api/v1/invites/{code}` shows which course a code opens, with `is_member` for the caller, and
`POST /api/v1/invites/{code}/join` joins it like `/courses/{course_id}/join`. Codes match regardless of
case, spaces or a dash. An unknown code is 404. The Supabase Edge Function serves the same three routes.

`GET /api/v1/lectures?course_id=1` lists course lectures, newest first, without
storage paths. `GET /api/v1/lectures/{lecture_id}/chunks` returns ordered
excerpts with `chunk_id`, `text`, nullable `topic_id`, `slide_no`, `start_s` and
`end_s`. Both require membership and use the caller's row-level permissions.
A lecture hidden by row-level security is indistinguishable from a missing one (404).

`GET /api/v1/lectures/{lecture_id}/summary` returns the stored summary with
source chunk IDs. It returns 404 until a summary is available.
`GET /api/v1/lectures/{lecture_id}/questions` returns the lecture's question
IDs, topic IDs, prompts and choices. An accessible lecture with no questions
returns an empty list. Both routes require access to the lecture's course.
`GET /api/v1/lectures/{lecture_id}/flashcards` returns the lecture's generated
cards in order (`card_id`, `position`, `front`, `back`, `chunk_id`, `topic_id`)
with the `start_s` and `slide_no` of each card's source excerpt; empty until
the worker writes them. The Supabase Edge Function also takes
`POST /api/v1/lectures/{lecture_id}/flashcards`, which writes cards for a
finished lecture that has none (one processed before cards existed).

`GET /api/v1/courses/1/readiness?topic_ids=1&topic_ids=2` returns exam readiness
for the signed-in student. Supply 1–100 `topic_ids` query parameters for topics
in the course. Repeated IDs count once. The student must be a course member.

The response includes `score`, the mean mastery across assessed topics, and
`coverage`, the fraction of selected topics with a mastery record. Both are
between 0 and 1. When the student has no mastery records for these topics,
`score` is `null` and `coverage` is 0. The response also includes
`assessed_topic_count` and `topic_count`.

`GET /api/v1/study-plan?course_id=1` returns the signed-in student's plan in
priority order. Each activity has a topic ID, action, suggested minutes and
its mastery estimate when available. The worker refreshes the plan when the
quiz job completes. The list is empty before the first plan is generated.
