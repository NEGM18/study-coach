# Staging runbook (issue #39)

Staging = branch `dev`. Railway rebuilds the API and the worker on every merge to `dev`; the smoke test then
checks health and one PDF upload end to end. Every model starts on `stub` (README 5.4).

Keys never go in Git, in chat, or in the app. Each value below is typed only into the Supabase, Railway or
GitHub settings page named.

## 1. Supabase staging project (owner: Omar or Amr)

1. supabase.com -> New project `study-coach-staging`, region eu-west-1 (same as dev).
2. SQL Editor: run each file in order, then the seed:
   `db/migrations/0001_init.sql` ... `0007_refresh_study_plan.sql`, then `db/seed/course_topics_seed.sql`.
3. Storage -> New bucket `lectures`, **private**, file size limit 50 MB.
4. Advisors -> Security: no warnings.
5. Update the "Applied" table in `db/README.md` in a PR.

## 2. Smoke-test student

1. Authentication -> Users -> Add user: an email you control, a strong password, "auto confirm".
2. SQL Editor (puts the student in Operating Systems, course 2):

```sql
insert into public.course_members (course_id, user_id)
select 2, id from auth.users where email = '<smoke email>';
```

## 3. Railway project `study-coach`, environment `staging`

Create empty `api` and `worker` services in the `staging` environment. Use the
repository root (`/`) as the build context and set each service's Dockerfile
path and health check in Railway.

| Service | Dockerfile path | Health check | Public domain |
| --- | --- | --- | --- |
| `api` | `services/api/Dockerfile` | `/api/v1/health` (60 s timeout) | Generate one for the app's `API_BASE_URL` |
| `worker` | `services/worker/Dockerfile` | — | — |

For new services, set the watch paths and restart policies directly in
Railway. Use `services/api/railway.json` and `services/worker/railway.json`
as references for those settings. [Railway configuration migration](https://docs.railway.com/infrastructure-as-code#migrating-from-config-as-code)

Variables (Settings -> Variables), from Supabase staging -> Project Settings -> API:

| Variable | `api` | `worker` |
| --- | :---: | :---: |
| `SUPABASE_URL` | yes | yes |
| `SUPABASE_ANON_KEY` | yes | |
| `SUPABASE_SERVICE_ROLE_KEY` | yes | yes |
| `SUPABASE_LECTURE_BUCKET` = `lectures` | yes | yes |
| `GEMINI_API_KEY` (staging key, with a spending alert) | | yes |
| `KNOWLEDGE_MODEL_VERSION` / `SPEECH_MODEL_VERSION` / `TOPICS_MODEL_VERSION` = `stub` | | yes |

Set the Supabase variables before deploying either service. Connect both
services to the GitHub repository `NEGM18/study-coach` on branch `dev` and
deploy the staging environment.

The worker image is about 2.8 GB (CPU-only torch, Tesseract with Arabic, ffmpeg) and needs about 2 GB RAM; the
API image is about 0.3 GB and fits in 512 MB. Both images were built and started in a container during PR
review (API health 200; worker imports and exits asking for its env vars).

## 4. GitHub secrets for the smoke test

Repository -> Settings -> Secrets and variables -> Actions -> New repository secret:
`STAGING_API_URL` (the api domain, `https://...`), `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_ANON_KEY`,
`SMOKE_EMAIL`, `SMOKE_PASSWORD`, `SMOKE_COURSE_ID` = `2`.

## 5. Check

- The workflow runs when Railway reports a successful staging deployment. To run it from the Actions tab,
  first put `.github/workflows/smoke.yml` on the repository's
  [default branch](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch).
- A passing run requires the upload settings, a healthy API, and a lecture and worker job that both reach
  `done` after a one-page PDF upload.
- Run the same check from a laptop with the smoke settings in `.env`.

  ```sh
  uv run --locked --python 3.12 --extra api --env-file .env \
    python -m scripts.smoke_test --base-url "https://<api-domain>" --require-upload
  ```

## Rollback

Railway -> service -> Deployments -> the previous deployment -> Redeploy. A model is rolled back by setting its
`*_MODEL_VERSION` back to `stub` and restarting the worker (README 5.4).
