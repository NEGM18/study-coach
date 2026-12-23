# Worker (issue #38)

Takes jobs from the `jobs` table one at a time (`worker_claim_job`, migration `0005_worker.sql`) and runs them
with `ml_core`:

| Job | Steps | Writes |
| --- | --- | --- |
| `lecture_slides` | download → `extract_file` → topics `clean_chunks` → `classify_chunks` | `lecture_chunks` (one per slide), `lectures.status`, draft `quiz_questions` |
| `lecture_audio` | download → `transcribe` → `label_segments` → `content_segments` → `segments_to_chunks` → `classify_chunks` | `lecture_chunks` (with `start_s`/`end_s`), `lectures.status`, draft `quiz_questions` |
| `quiz_attempt` | the student's attempts → `predict_mastery` → study plan | `topic_mastery`, `study_plan_items` |

Model versions come from `KNOWLEDGE_MODEL_VERSION`, `SPEECH_MODEL_VERSION` and `TOPICS_MODEL_VERSION`
(`ml_core/registry.py`). A failed job goes back to `pending` until it has been tried `max_tries` times
(`services/worker/config.yaml`), then it is `failed` with the error; the worker keeps running. Quiz drafts need
`GEMINI_API_KEY` and are skipped without it; a draft that fails is skipped, not fatal.

## Hand-off from the Edge Function (models on the app's path)

The app talks to the Supabase Edge Function (`supabase/functions/api`). With `WORKER_URL` and `WORKER_SECRET`
set there, and the same `WORKER_SECRET` set here, it hands every lecture and quiz job to this worker, so
Models B and C read each lecture and Model A scores each quiz answer:

| Endpoint | What it does |
| --- | --- |
| `GET /health` | `ok` or `degraded`, and for each model the version asked for, the version running and any missing weights |
| `POST /jobs/<id>/run` | quiz job: claimed and run now, answers 200 when mastery is saved; lecture job: wakes the poll loop, answers 202 |

The Edge Function falls back to its own Gemini processing (and the knowledge stub for mastery) only when the
worker can't be reached, refuses the secret, gives up on a lecture, or stops beating for 3 minutes. Each job's
`payload.path` (`worker` or `gemini`), `payload.models` and the lecture API's `processed_by` show which ran.

Model weights: at start-up the worker checks each wanted version's weights (paths from the model YAMLs named in
`config.yaml` under `model_configs`). With `GDRIVE_CREDENTIALS_DATA` set it first runs `dvc pull` for the missing
ones. Whatever is still missing steps down (knowledge v2 -> v1 -> stub, speech and topics v1 -> stub), is logged
at ERROR level and shows as `degraded` in `/health`.

Railway: give the worker service a public domain (Settings -> Networking), set `WORKER_SECRET`,
`GDRIVE_CREDENTIALS_DATA` and the three `*_MODEL_VERSION` variables, then on Supabase:
`supabase secrets set WORKER_URL=https://<worker domain> WORKER_SECRET=<same secret>`. Check with
`GET <edge function>/api/v1/health`, which reports whether the worker is reachable and which models it runs.

## Run locally

Apply the files in `db/migrations/` to the Supabase dev project in order. Then, with the same `.env` as the API:

```bash
uv run --locked --python 3.12 --extra speech --extra topics --extra asr --env-file .env \
  python -m services.worker.main --config services/worker/config.yaml
```

Add `--once` to run a single job and exit. Tests (mocked database): `uv run pytest ml_core/tests/test_worker.py`.

## Lecture summaries

Call `generate_lecture_summary(chunks)` from `services.worker.lecture_summary` with the extracted
chunks for one lecture. It returns up to four short excerpts with their source chunk IDs. Each
excerpt must appear verbatim in the cited chunk. The helper uses the same server-side
`GEMINI_API_KEY` and optional `GEMINI_MODEL` as quiz generation. It raises `LectureSummaryError`
if it cannot return a grounded summary.

Lecture jobs call it after the chunks are saved (W3-03) and upsert the result into
`lecture_summaries` by `lecture_id`, so a re-processed lecture gets a fresh summary. Without
`GEMINI_API_KEY`, or when the summary is rejected, the job logs a warning and still ends `done`.

The offline tests use [synthetic Arabic and English lectures](../../evals/fixtures/lecture_summary_cases.json)
and mocked Gemini responses.

```bash
uv run pytest ml_core/tests/test_lecture_summary.py
```
