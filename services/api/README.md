# Study Coach API

The API verifies a Supabase access token on each `/api/v1` request except
`GET /api/v1/health`. Configure the process using the Supabase settings in
`.env.example`. For live requests, use the dev Supabase project, apply
`db/migrations/0003_api_writes.sql` after the existing migrations, and create a
private Storage bucket matching `SUPABASE_LECTURE_BUCKET`.

From the repository root, the draft can be run and tested with temporary
dependencies while the project's `api` extra is pending review.

```sh
uv run --no-project --python 3.12 --with fastapi --with httpx --with uvicorn uvicorn services.api.main:app
uv run --no-project --python 3.12 --with fastapi --with httpx --with pytest python -m pytest services/api/tests
```

Open `/docs` for the OpenAPI UI. To upload a lecture, send the file as the raw
request body to `POST /api/v1/lectures`. Set its MIME type as `Content-Type` and
pass `course_id`, `title`, and `source_type` in the query string. Supported
formats are listed in OpenAPI. The API responds with the queued lecture and job
IDs. The worker handles content processing.

`POST /api/v1/quiz-attempts` accepts the question ID and the zero-based
`selected_index`, plus the attempt order and optional timing, attempt and hint
counts. The database grades the answer and queues a mastery job in the same
transaction as the attempt.
