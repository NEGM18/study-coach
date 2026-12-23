# Fair-use limits and LLM cost tracking

Deliverable 7: Gemini features "with cost tracking and fair-use limits per student". Payments and the paid
tiers (100 / 200 / 300 EGP) are not built; the limits are.

## What is counted

Per student, per calendar month in Cairo (resets on the 1st):

| Metric | Charged when | Amount |
| --- | --- | --- |
| `lecture_minutes` | an audio or video lecture is uploaded and starts processing | its length in whole minutes (from the file header, else estimated from its size) |
| `quiz_generations` | any lecture starts processing (it writes the summary, quiz and flashcards), or `POST /lectures/{id}/flashcards` writes a new deck | 1 |
| `coach_messages` | `POST /chat` answers | 1 (refunded when the coach could not answer) |

A voice question (`POST /chat/transcribe`) is refused when no coach messages are left, but isn't charged: the
question it turns into is charged by `/chat`.

A lecture is charged once, to the student whose upload starts processing. A lecture served from a classmate's
copy starts no processing and costs nothing.

## Limits and plans

`supabase/functions/api/fair_use.json` holds the plans, their limits (`null` = no limit), the period and the
time zone. Every student is on `default_plan` (`pilot`) unless `public.student_plans` names another plan:

```sql
insert into public.student_plans (user_id, plan_id) values ('<auth user id>', 'tier_200')
on conflict (user_id) do update set plan_id = excluded.plan_id, updated_at = now();
```

The starting numbers are guesses for the pilot; tune them from `public.student_llm_costs`. Changing the JSON needs
an Edge Function redeploy.

## API

- `GET /api/v1/usage`: `plan`, `price_egp`, `period_start`, `resets_on`, and `metrics` rows with `metric`, `used`,
  `limit`, `remaining`. The app shows it on the profile screen.
- A request over a limit answers **429** with `detail` and `code: "usage_limit_reached"`, `metric`, `used`,
  `limit`, `requested`, `remaining`, `plan`, `resets_on`. The app explains it in the chat, on the upload screen
  and on the flashcards screen.

## Cost tracking

Every Gemini call (Edge Function and worker) writes its model and token counts to `public.llm_calls`, tagged with
the student (their own requests) or the lecture (processing, charged to its uploader). `public.student_llm_costs`
sums calls, tokens and dollars per student, month, feature and model. Dollars need a price row per model in
`public.llm_prices` (US dollars per million tokens, from Google's price list); a model without one shows tokens
only. All of this is readable by the service role only.

## Deploy

1. Apply `db/migrations/0015_fair_use.sql`.
2. Redeploy the Edge Function (`supabase functions deploy api`) and the worker.
3. Fill `public.llm_prices` for the models in use (`GEMINI_MODEL` and the fallbacks in `index.ts`).

The FastAPI service (`services/api`) does not enforce these limits; the app talks to the Edge Function.
