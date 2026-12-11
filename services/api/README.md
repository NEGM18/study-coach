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

`POST /api/v1/courses/{course_id}/join` enrolls the signed-in student in the
course (`role = "student"` under Row Level Security) and is idempotent if the
student is already enrolled. `GET /api/v1/courses/{course_id}/lectures` lists
the course's lectures in reverse chronological order without exposing private
storage paths. `GET /api/v1/lectures/{lecture_id}/chunks` returns the
topic-tagged chunks for an accessible lecture.

`GET /api/v1/lectures/{lecture_id}/summary` returns the stored summary with
source chunk IDs. It returns 404 until a summary is available.
`GET /api/v1/lectures/{lecture_id}/questions` returns the lecture's question
IDs, topic IDs, prompts and choices. An accessible lecture with no questions
returns an empty list. Both routes require access to the lecture's course.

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
