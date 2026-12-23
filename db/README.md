# Database (Supabase Postgres)

- `migrations/NNNN_description.sql`: applied in order, once per environment. Never edit an applied file; add the next number.
- `seed/course_topics_seed.sql`: generated from `seed/course_topics_seed.json` (5 courses, 63 topics); safe to re-run.
- `ml_core/tests/test_schemas.py` checks that every `ml_core/schemas.py` field is a column in the migrations.
- `tests/run.sh` applies every migration to an empty Postgres (with stand-ins for Supabase's `auth` schema and
  roles) and runs the `tests/*_test.sql` checks; CI runs it on every PR. Locally:
  `PGHOST=localhost PGUSER=postgres db/tests/run.sh`.

## Applied

| Environment | Supabase project | Applied | Date |
| --- | --- | --- | --- |
| dev | `study-coach-dev` (eu-west-1) | 0001–0007, seed | 2026-12-10 |
| staging | `study-coach-staging` (eu-west-1) | 0001–0007, seed | 2026-12-10 |
| production | not created yet | — | — |

Update this table in the PR that applies a migration.

## How to apply

Supabase dashboard -> SQL Editor: paste each new migration in order, then the seed. Or with psql and the
project's connection string (kept out of Git):

```bash
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f db/migrations/0001_init.sql
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f db/migrations/0002_harden_functions.sql
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f db/seed/course_topics_seed.sql
```

Afterwards, check Dashboard -> Advisors -> Security shows no warnings.

## Shared processing for a class (0014)

A lecture file uploaded again in the same course (same bytes, SHA-256 in `lectures.content_sha256`) is not
stored or processed again: the API returns the class's lecture (`is_shared` in `POST /lectures`), and
`lecture_uploads` records every student who uploaded it (`is_first` marks the upload that was processed).
Quiz attempts, mastery and study plans stay per student. After applying 0014, hash the lectures that were
already done, so their files are shared too (worker env vars):

```bash
python -m services.worker.backfill_hashes --limit 500
```

## Access model

- The app holds only the URL and the **anon** key; Row Level Security decides what each student sees:
  their own `users`, `quiz_attempts`, `topic_mastery` and `jobs` rows, and a course's topics, lectures,
  chunks and questions only after joining it (`course_members`). The course catalog is readable when signed in.
- The API and worker use the **service-role** key (server only, never in the app); it bypasses RLS to write
  lectures, chunks, jobs and `topic_mastery`.
- A new sign-up gets a `users` row automatically (trigger on `auth.users`).
