# AI Study Coach

A study coach for Egyptian university students, delivered as a Flutter app for Android and iOS. Students upload lectures and get summaries and quizzes. The app builds a study plan that re-plans after every quiz and shows a readiness score for each exam.

This README is the team's rulebook: folder structure, code rules, Git workflow and deployment rules. `CLAUDE.md` holds the same code rules in the form Claude reads, so keep the two in sync.

---

## 1. Team and models

| Model | What it does in the app | Lead | Partner | Code |
| --- | --- | --- | --- | --- |
| A — Student knowledge model | Predicts mastery per topic from quiz answers | Amr | Hager | `ml_core/knowledge/`, `ml/knowledge/` |
| B — Lecture speech-to-text | Transcribes Egyptian lectures mixing Arabic and English | Omar Negm | Fares | `ml_core/speech/`, `ml/speech/` |
| C — Lecture topic classifier | Tags each lecture chunk with its course topic | Omar Mustafa | Mariam | `ml_core/topics/`, `ml/topics/` |

Omar Negm is the team lead and reviews every PR; Amr reviews Omar's. Tasks live on the [project board](https://github.com/users/NEGM18/projects/4). Week 1 issues #1–#28 match the Week 1 Data Plan tracker; Week 2 issues #35–#57 are tasks W2-01 to W2-23 in `docs/week2_plan.pdf` (W2-NN = issue #(34+NN)). Current status and the plan: [section 7](#7-status-and-roadmap).

---

## 2. Folder structure

```
study-coach/
├── ml_core/                     # shared package: training AND the app's worker import it
│   ├── schemas.py               # app-shaped rows: Attempt, Segment, Chunk, Topic, TopicPrediction
│   ├── text_normalize.py        # shared Arabic rules (Amr)
│   ├── cleaning_log.py          # logs rows in/out per cleaning step (Amr)
│   ├── registry.py              # get_predictor(model): picks stub/v1/... from *_MODEL_VERSION env vars
│   ├── knowledge/               # features.py, predict.py            (model A — Amr)
│   ├── speech/                  # audio.py, predict.py               (model B — Omar Negm)
│   ├── topics/                  # extract.py, clean.py, predict.py   (model C — Mariam, Omar Mustafa)
│   └── tests/                   # unit tests + contract tests for every predict()
├── ml/                          # training only; the app never imports it
│   ├── knowledge/ speech/ topics/
│   │   ├── notebooks/           # exploration only: 01_eda.ipynb, 02_checks.ipynb
│   │   ├── scripts/             # build_dataset.py, split.py, train.py
│   │   ├── configs/             # thresholds and paths in YAML, never in code
│   │   └── data_card.md         # source, license, cleaning counts, splits, known issues
│   └── data/                    # NOT in Git — tracked with DVC
│       ├── raw/                 # untouched downloads and recordings, read-only
│       ├── interim/             # extracted and partly cleaned
│       ├── processed/           # final, app-shaped, split, ready to train
│       └── models/              # <model>_model_v<n>/ + model_card.md (from Week 2)
├── apps/mobile/                 # Flutter app for Android and iOS (from Week 2) — see apps/mobile/README.md
│   ├── lib/core/                # config, API client, router, theme, shared widgets
│   ├── lib/features/<feature>/  # data/ domain/ presentation/ per feature
│   ├── lib/l10n/                # app_ar.arb (default), app_en.arb
│   ├── test/ integration_test/
│   └── config/                  # <flavor>.json for --dart-define-from-file (only .example in Git)
├── services/
│   ├── api/                     # FastAPI (from Week 2)
│   └── worker/                  # processing jobs; imports ml_core
├── db/
│   ├── migrations/              # numbered SQL files: 0001_init.sql, 0002_...
│   └── seed/                    # course_topics_seed.json, catalog.json
├── evals/                       # LLM and model quality checks
├── tests/fixtures/              # small, anonymized sample files only
├── docs/                        # labeling guide, QA checklists, week plans (week2_plan.pdf)
├── .github/                     # CI, PR template, issue template
├── CLAUDE.md                    # code rules for Claude
├── CONTRIBUTING.md              # short version of sections 4–5
├── pyproject.toml               # Python package + Ruff + pytest config
└── .env.example                 # every env var, no values
```

**Where does my code go?**

| If your code… | Put it in |
| --- | --- |
| prepares data the app will also see (normalize, extract, cut audio, build features) | `ml_core/<model>/` |
| predicts something for the app | `ml_core/<model>/predict.py` |
| is a one-off dataset build, split or training run | `ml/<model>/scripts/` |
| only explores or plots | `ml/<model>/notebooks/` |
| tests anything in `ml_core/` | `ml_core/tests/` |
| is a screen, widget or provider for one feature | `apps/mobile/lib/features/<feature>/presentation/` |
| calls our API from the app | `apps/mobile/lib/features/<feature>/data/` through `core/network/api_client.dart` |
| is used by two or more features in the app | `apps/mobile/lib/core/` |

---

## 3. Code rules

### 3.1 The three integration rules

1. **One pipeline, two uses.** All preprocessing lives in `ml_core/`, which both training scripts and the app's worker import. Preprocessing never lives only in a notebook or training script.
2. **App-shaped data.** Datasets use the same column names and types as the app tables (`quiz_attempts`, `lecture_chunks`, `course_topics`, `topic_mastery`). Row formats are defined once in `ml_core/schemas.py`.
3. **Fixed `predict()` contracts.** Each model exposes one function with typed input and output. Week 1 builds a stub; the trained model later replaces it behind the same function, and the stub stays as the fallback.

| Model | Function | Input | Output | Saved to app table | Week 1 stub |
| --- | --- | --- | --- | --- | --- |
| A | `predict_mastery(history, topic_id)` | `list[Attempt]` | `float` in [0, 1] | `topic_mastery` | Smoothed correct rate on the topic |
| B | `transcribe(audio_path)` | `str` path | `list[Segment]` | `lectures`, `lecture_chunks` | Gemini audio transcription |
| C | `classify_chunks(chunks, topics)` | `list[Chunk]`, `list[Topic]` | `list[TopicPrediction]` | `lecture_chunks` | Embedding similarity to syllabus topics |

### 3.2 Naming

Code and names are in English; only user-facing text is in Arabic.

| What | Style | Example |
| --- | --- | --- |
| Python variables and functions | snake_case | `lecture_id`, `build_features()` |
| Python classes | PascalCase | `Attempt`, `CleaningLog` |
| Constants | UPPER_SNAKE_CASE | `MAX_CLIP_SECONDS = 30` |
| Python files | snake_case | `text_normalize.py` |
| Booleans | `is_` / `has_` prefix | `is_correct`, `has_english` |
| Prediction functions | verb + object, typed with `schemas.py` | `transcribe(audio_path: str) -> list[Segment]` |
| Table columns | exactly the app's database column names | `user_id`, `topic_id`, `is_correct` |
| Dataset files | `<model>_<stage>_v<n>.<ext>` | `kt_processed_v1.parquet`, `speech_test_v1.jsonl` |
| Model files | `<model>_model_v<n>/` + `model_card.md` | `speech_model_v1/` |
| Audio | FLAC, 16 kHz, mono | `ds_lec03_seg0042.flac` |
| Raw recordings | `<course>_lec<nn>_<yyyymmdd>.<ext>` | `ds_lec03_20261102.m4a` |
| Scripts | run as modules with a config | `python -m ml.speech.scripts.build_dataset --config ml/speech/configs/build.yaml` |
| Configs | `<step>.yaml` | `build.yaml`, `train.yaml` |
| Migrations | `NNNN_description.sql` | `0002_course_topics.sql` |
| Env vars and dart-defines | UPPER_SNAKE_CASE | `GEMINI_API_KEY`, `API_BASE_URL` |

### 3.3 Writing code

- Python 3.12. Type hints on every function. Ruff for lint and format (`uv run ruff check . && uv run ruff format .`).
- Functions under about 50 lines; split anything longer.
- Code in `ml_core/` takes its inputs as arguments and never reads from `ml/data/`, so the worker can call it on a single upload.
- Thresholds, paths and model versions go in YAML configs, not in code.
- No new library without asking Omar first; add it to `pyproject.toml` in the same PR.
- No `print` in `ml_core/`; use `logging`. Scripts in `ml/` may print summaries.
- No secrets, API keys or real student data in code, commits, issues or chats.

### 3.4 Data rules

- `ml/data/` is never committed to Git. Use DVC: `dvc add <path>`, `dvc push`, commit the `.dvc` file.
- `ml/data/raw/` is read-only: never edit a downloaded or recorded file. Every change is a script you can re-run.
- Every cleaning step logs rows in, rows out and a reason with `ml_core.cleaning_log.CleaningLog`.
- Random seed 42 everywhere. Splits are by student, speaker or lecture — never by random row — so nothing leaks between train and test.
- Every dataset has `ml/<model>/data_card.md`: source, license, size, cleaning steps with counts, splits, known issues.
- Privacy: hash user IDs, no names (professors are P1, P2…), record lectures only with permission. Never paste raw student data, audio or keys into Claude; schemas and a few made-up rows are fine.

### 3.5 Arabic text normalization

Always use `ml_core.text_normalize`; never write your own version.

| Function | Rules |
| --- | --- |
| `normalize_for_training()` | Remove diacritics and tatweel; unify alef forms (أ إ آ -> ا); Arabic-Indic digits -> Western; English words stay in Latin script, lowercased; remove non-speech tags like [music]; collapse spaces |
| `normalize_for_eval()` | Everything above, plus ى -> ي, ة -> ه, and punctuation removed |

Transcribe what the speaker says, in the script they say it in. Don't translate, correct grammar, or convert dialect to MSA.

### 3.6 Flutter app rules (`apps/mobile/`)

**Stack:** Flutter stable, Riverpod (state), go_router (navigation), dio (HTTP), supabase_flutter (auth only), freezed + json_serializable (models), very_good_analysis (lints), flutter_localizations + ARB files (Arabic and English).

| What | Style | Example |
| --- | --- | --- |
| Dart files and folders | snake_case | `quiz_screen.dart`, `study_plan/` |
| Classes, widgets, enums | UpperCamelCase | `QuizScreen`, `ReadinessCard` |
| Variables, functions, params | lowerCamelCase | `lectureId`, `fetchSummary()` |
| Constants | lowerCamelCase (Dart style) | `const maxUploadMb = 50;` |
| Private members | leading underscore | `_selectedTopic` |
| Booleans | `is` / `has` prefix | `isCorrect`, `hasAccess` |
| Screens / widgets / providers | suffix by kind | `QuizScreen`, `QuizCard`, `quizProvider` |
| Routes | kebab-case paths | `/courses/:courseId/quiz` |
| Translation keys (ARB) | lowerCamelCase, grouped by feature | `quizSubmitButton` |

- **Feature-first folders.** Each feature has `data/` (API + JSON models), `domain/` (entities, logic) and `presentation/` (screens, widgets, providers). Features never import each other's `data/`; share through `core/`.
- **The app never calls Gemini or any model directly.** It talks only to our API through `core/network/api_client.dart`. All AI calls, keys and cost limits stay on the server.
- **JSON stays snake_case** on the wire. Dart models use `@JsonSerializable(fieldRename: FieldRename.snake)`, so `lecture_id` maps to `lectureId`.
- **Arabic first and right-to-left.** Every user-facing string goes in `lib/l10n/*.arb`, never hard-coded. Use `EdgeInsetsDirectional` and `AlignmentDirectional`, not left/right, so layouts flip correctly.
- **No business logic in widgets.** Widgets read providers and render; logic lives in `domain/` or providers.
- **Generated files** (`*.g.dart`, `*.freezed.dart`) are not edited by hand; run `dart run build_runner build`.
- `dart format` and `flutter analyze --fatal-infos` must pass. No `print`; use `debugPrint` or a logger.
- Config comes only from `--dart-define-from-file=config/<flavor>.json`: `API_BASE_URL`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `FLAVOR`. Nothing secret goes in the app — anything in an app can be extracted.

### 3.7 Testing

| Type | What it covers | Runs when |
| --- | --- | --- |
| Unit tests (`pytest`) | Every cleaning, feature and extraction function | Every PR in CI |
| Contract tests | Every `predict()` returns valid app-shaped output | Every PR in CI |
| Flutter unit and widget tests (`flutter test`) | Providers, models, key widgets in Arabic (RTL) and English | Every PR in CI |
| Flutter integration tests | Sign up -> upload a lecture -> take a quiz -> see the plan | Before each release |
| Data checks | Spot-checks of processed samples against raw (20–30 per dataset) | Before a dataset version is pushed |
| Model evaluation | Test-set score vs. the stub and the baseline | Before a model is released |

- Test files mirror the code: `ml_core/topics/clean.py` -> `ml_core/tests/test_topics_clean.py`; `lib/features/quizzes/presentation/quiz_screen.dart` -> `test/features/quizzes/presentation/quiz_screen_test.dart`.
- Contract tests are marked `xfail` until the stub exists. Remove the marker in the PR that builds it.
- A bug becomes an issue with steps to reproduce, then a test that fails before the fix.

---

## 4. Git workflow

### 4.1 Branches

| Branch | Purpose | Who merges |
| --- | --- | --- |
| `main` | Production. Week 1: all data work merges here. | Omar, through reviewed PRs only |
| `dev` | Staging. Created in Week 2 when app code starts; app work merges here. | Omar or Amr, through reviewed PRs |
| `data/<model>-<task>` | Data and ML work | — |
| `feature/<issue>-<short-name>`, `fix/<issue>-<short-name>` | App work (from Week 2) | — |

### 4.2 Commits

Conventional Commits, one change per commit:
`feat(speech): add VAD segmentation` · `fix(topics): keep slide titles during header removal` · `test(knowledge): no-future-leak check` · `data(topics): add topics_processed_v1` · `docs: update data card`

### 4.3 Delivering a task

1. Move your issue to **In Progress** on the board.
2. `git checkout main && git pull && git checkout -b data/<model>-<task>`
3. Build it, run it on real data, add or update tests.
4. `uv run pytest && uv run ruff check . && uv run ruff format --check .`
5. Open a PR with the template and link the issue (`Closes #12`).
6. The reviewer approves or requests changes within 24 hours.
7. Squash-merge, check the result, and close the issue with proof: counts from `cleaning_log.csv`, a screenshot or 5 sample rows.

### 4.4 Review rules

- Omar reviews every PR; Amr reviews Omar's. Fares and Hager ask their pair lead for a first look before requesting Omar.
- Keep PRs under about 400 changed lines; split bigger work.
- The reviewer checks that it works, follows these rules, has tests, and has no secrets or raw data.

### 4.5 Definition of Done

- [ ] Merged with CI green
- [ ] Tests added or updated
- [ ] Data (if any) pushed to DVC and the `.dvc` file committed
- [ ] Data card or model card updated if anything changed
- [ ] Issue closed with proof

---

## 5. Deployment rules

### 5.1 Environments

Each environment has its own database and keys, so testing never touches real students.

| Environment | Branch | Mobile app (flavor) | API and worker | Database | Deploys |
| --- | --- | --- | --- | --- | --- |
| Local | your branch | Emulator or your phone, `config/dev.json` | localhost:8000 | Supabase dev project | You run it |
| Staging | `dev` | Test build via Firebase App Distribution, `config/staging.json` | Railway staging | Supabase staging project | API and worker automatically on every merge; app build by Omar Mustafa when the app changed |
| Production | `main` | Google Play (internal testing during the pilot), `config/prod.json` | Railway production | Supabase production project | Weekly release by Omar |

Week 1 has no deployments: data work merges into `main` and only CI runs.

### 5.2 Mobile app builds

- **One codebase, three flavors.** The flavor only changes `config/<flavor>.json`: `flutter build apk --release --dart-define-from-file=config/staging.json`.
- **Pilot on Android first.** The 20 pilot students get the app through Google Play internal testing (or Firebase App Distribution for quick staging builds). iPhone users need the Apple Developer Program ($99/year) and TestFlight; decide in Week 3 based on how many pilot students use iPhones.
- **Versioning.** `pubspec.yaml` `version: <major>.<minor>.<patch>+<build>`. The minor number is the week (`0.2.0` = Week 2), and the build number goes up by 1 on every build uploaded anywhere.
- **Signing.** The Android upload keystore and `key.properties` are never committed. Omar keeps the keystore and a backup; losing it means the app can't be updated on Google Play.
- **The app and the API must stay compatible.** The API only adds fields under `/api/v1`; it never renames or removes one while an older app version is installed. Breaking changes go to `/api/v2`.
- **Before a build goes out:** `flutter analyze` and `flutter test` pass, the integration test passes on staging, and it's checked on one real Android phone in Arabic and English.

### 5.3 Weekly release (end of each week, after the Day 7 review)

1. Everything planned for the week is merged into `dev` and checked on staging.
2. The manual QA checklist in `docs/qa/` is run on staging; bugs become issues.
3. Omar opens a release PR from `dev` to `main`, titled `release: week-<n>`, and merges after the demo.
4. Amr applies new migrations to production and checks the health endpoint.
5. If the app changed, Omar Mustafa bumps the version in `pubspec.yaml`, builds with `config/prod.json` and uploads it to Google Play internal testing. The API goes out first, then the app.
6. Omar tags the release: `git tag v0.<week>.0 && git push --tags`.
7. If production breaks: revert the release PR on `main` (a new revert commit, never a force-push) and redeploy. An app build can't be pulled back from phones, so fix forward with a new build, and keep the API compatible with the version already installed.

### 5.4 Deploying a model into the app

A trained model replaces its stub only when every box is ticked:

- [ ] It beats its stub on the held-out test set (and model A beats the PFA baseline: AUC 0.717 on the original file; re-measured on `kt_processed_v1` in W2-09, and that number is the bar)
- [ ] Its weights are versioned in DVC as `<model>_model_v<n>/` with a `model_card.md`: data version, metrics, known failures
- [ ] Its `predict()` passes the same contract tests as the stub
- [ ] It meets its speed target on our server: A under 100 ms per call, C under 5 s per lecture, B at most half the audio's length
- [ ] It runs inside the worker on staging for at least one full day of real uploads without errors

**How the switch works.** The worker picks each model's version from an env var: `KNOWLEDGE_MODEL_VERSION`, `SPEECH_MODEL_VERSION`, `TOPICS_MODEL_VERSION`. The value is `stub`, `v1`, `v2` and so on. Releasing a model means changing that value on staging, then on production during the weekly release.

To try the knowledge model locally, fetch the trusted `knowledge_model_v1` bundle from DVC and set `KNOWLEDGE_MODEL_VERSION=v1`. In a source checkout, the predictor reads `ml/knowledge/configs/predict.yaml` regardless of the working directory. Set `KNOWLEDGE_MODEL_CONFIG` to use a different YAML file or to configure an installed wheel. Relative `model_path` entries resolve from the YAML file, and `features.json` must sit beside the model. A v1 request with attempt history raises an error if the bundle cannot load or score. Empty history returns the 0.5 prior. Restart the process after replacing a successfully loaded bundle to pick up the new files.

**Rollback** means setting the variable back to the previous version or `stub` and restarting the worker. No code change is needed.

### 5.5 Database changes

- Every change is a new numbered file in `db/migrations/`. Never edit an old one.
- Amr applies it on staging first, then on production during the weekly release.
- Changes to `quiz_attempts`, `lecture_chunks` or `course_topics` must update `ml_core/schemas.py` in the same PR.

### 5.6 Secrets

- `.env.example` lists every variable with no values and is committed. `.env` is in `.gitignore`.
- The mobile app holds only `API_BASE_URL`, `SUPABASE_URL` and the Supabase **anon** key, protected by Row Level Security. Never put the Gemini key, the service-role key or any other secret in the app: anything inside an app can be extracted.
- Dev keys are shared privately by Amr. Staging and production keys live only in Railway and GitHub secrets; the app's `config/*.json` files and the Android keystore live with Omar and are shared privately.
- Only Omar and Amr can see production keys. Each environment has its own Gemini key with a spending alert.
- A key that was ever committed or pasted in a chat is revoked and replaced the same day.

---

## 6. Getting started

```bash
git clone https://github.com/NEGM18/study-coach.git
cd study-coach
pip install uv                          # once
uv sync --extra dev                     # ml_core + test tools; add --extra speech or --extra topics as needed
                                        # model B: .m4a recordings also need ffmpeg on PATH (winget install ffmpeg)
uv run pytest                           # passes, with contract tests marked xfail until stubs exist
uv run ruff check . && uv run ruff format --check .
uv run dvc pull                         # setup and Google authentication: docs/dvc_setup.md (issue #11)

# Mobile app (from Week 2, after the Flutter project is created — see apps/mobile/README.md)
cd apps/mobile
cp config/dev.json.example config/dev.json   # fill in dev values from Amr
flutter pub get
flutter run --dart-define-from-file=config/dev.json
```

Daily async standup in the team chat by 10 pm: done, next, blocked. Stuck for more than an hour after two or three different prompts? Post in the chat instead of looping.

---

## 7. Status and roadmap

*Updated 2026-12-13 (Week 3 in progress on `dev`; `main` is at `release: week-2`, PR #110).*

### 7.0 Model status (2026-12-13)

| Model | Serving in the app | Best trained version | Held-out result | Model card |
| --- | --- | --- | --- | --- |
| A — knowledge | `stub` | `v2` (`KNOWLEDGE_MODEL_VERSION=v2`) | ASSISTments test AUC 0.7295 (stub 0.6976, PFA bar 0.7340); best accuracy (0.7156), log-loss (0.5651) and calibration (ECE 0.0063); EdNet transfer AUC 0.6531; 4.1 ms/call | `ml/knowledge/model_card.md` |
| B — speech | Gemini `stub` + Gemini segment types | `v1` (`SPEECH_MODEL_VERSION=v1`, Whisper-small fine-tuned on public ArzEn) | ArzEn test (1,416 clips, 13 unseen speakers): CER 0.191 / WER 0.382 vs zero-shot Whisper-small 0.550 / 0.789; English-word recall 0.794; RTF 0.436. Gemini stub comparison and worker RTF/RAM run (`measure_worker.py`) wait for a key / benchmark run. Segment types: CONTENT F1 0.988 | `ml/speech/model_card.md` |
| C — topics | `stub`; `v1` beats it and is ready for its staging day | `v1` (`TOPICS_MODEL_VERSION=v1`, E5 pairwise) | Human-verified OS test (`n=85`): accuracy 0.8353 / macro-F1 0.4170 vs stub 0.4000 / 0.1044 (overall active courses `n=274`: 0.8394 / 0.5133); 1.72 s per 40-chunk lecture | `ml/topics/model_card.md` |

The app talks to the models only through `predict_mastery`, `transcribe` / `label_segments` / `content_segments`,
and `classify_chunks`; switching a version is an env var change (5.4).

### 7.1 Week 1 — finished (2026-11-19)

- **Shared:** `schemas.py`, `cleaning_log.py`, `text_normalize.py` (one test per rule), DVC remote (`docs/dvc_setup.md`), CI (83 tests initially).
- **A — knowledge:** ASSISTments (`346,860 -> 253,278`) and EdNet sample (`652,345 -> 638,684`) in DVC, student splits, `features.py`, `predict_mastery()` stub, 20/20 spot check.
- **B — speech:** `audio.py` (16 kHz FLAC, loudness, VAD), `transcribe()` Gemini stub, `build_dataset.py` pipeline.
- **C — topics:** Topic lists, labeling guide, seed, `extract.py` (PDF/PPTX/OCR), `clean.py`, Label Studio pre-labels, `classify_chunks()` stub (`654 -> 557` OS chunks).

### 7.2 Week 2 — finished (`release: week-2`, PR #110 on `main`)

All Week 1 checkup issues (circular C evaluation, kappa check, professor anonymization, YAML config for keywords, re-measured PFA baseline, `db/migrations/`) were resolved in Week 2:

- **Backend & Staging (`dev` -> Railway + Supabase):** Created `dev` branch, Supabase `dev` & `staging` projects (`0001_init.sql`–`0005_worker.sql` + `course_topics_seed.sql`), FastAPI `/api/v1` service (`services/api/` — auth, 50 MB chunked lecture upload staging, quiz attempts, mastery), worker (`services/worker/` — `lecture_slides`, `lecture_audio`, `quiz_attempt` jobs + `ml_core/registry.py`), Dockerfiles, and staging smoke workflow (`.github/workflows/smoke.yml`, `scripts/smoke_test.py`, `docs/deploy/staging.md`).
- **Model A — knowledge:** Trained and evaluated `knowledge_model_v1` and `knowledge_model_v2` (`ml/knowledge/eval_v1.md`, `model_card.md`); re-measured PFA bar at `0.7340` AUC; added runtime loader (`KNOWLEDGE_MODEL_VERSION=v1|v2`).
- **Model B — speech:** Built ArzEn v1 dataset (`5,920` clips / `11.30 h`), fine-tuned `speech_model_v1` (`CER 0.191`, `WER 0.382`, `RTF 0.436`), and added Gemini segment-type filtering (`label_segments`, `content_segments`; `CONTENT F1 0.988` on 578 reviewed units). Replaced the people-dependent recording/MGB-3 tasks with public CC BY-SA 4.0 ArzEn and automated error checks (`ml/speech/data_card.md`).
- **Model C — topics:** Completed 200-slide blind double annotation (`kappa = 0.9338`), anonymized professor names (`P1`, `P2`…), expanded corpus to courses `4` (`embedded_systems`) & `5` (`software`) (`0003_add_embedded_software_topics.sql`, `topics_processed_v2.parquet`, `1,832` active chunks), and trained `topics_model_v1` (E5 pairwise ranker, `0.8353` OS test accuracy, `1.72 s` per 40-chunk lecture).
- **QA docs:** Added `docs/qa/week2_checklist.md`.
- **Carried into Week 3:** `v0.2.0` git tag on `main`, Flutter app screens & staging build (W2-22/W2-23), real-phone QA, and model production gates.

### 7.3 Week 3 — in progress on `dev` (target release `v0.3.0`, Day 7 = 2026-12-15)

**Merged to `dev`:**
- **Database (`db/`):** `0006_summary_and_study_plan.sql` (`lecture_summaries`, `study_plan_items`) and `0007_refresh_study_plan.sql` (`refresh_study_plan` RPC) applied to Supabase `dev` and `staging` on 2026-12-10 (`db/README.md`, PRs #87, #86, #113).
- **API (`services/api/`):** Added `GET /api/v1/courses/{course_id}/readiness` (PR #83), `GET /api/v1/lectures/{lecture_id}/summary` and `/questions` (PR #88), and `GET /api/v1/study-plan` (PR #89).
- **Worker (`services/worker/`):** Added grounded Gemini lecture summary generation (`generate_lecture_summary`, up to 4 verbatim-cited excerpts; PR #82, #111), Gemini quiz draft generation, and automatic rule-based study-plan refresh on `quiz_attempt` jobs (`ml_core/knowledge/study_plan.py`, PR #89).
- **Evals & Speech benchmark (`evals/`, `ml/speech/`):** Added offline + live `--generate` evaluators for `evals.lecture_summary` (PR #111) and `evals.quiz_generator` (PR #75, #76, #112), plus worker RTF and peak-RAM benchmarking script `ml/speech/scripts/measure_worker.py` (W3-16, PR #112).
- **Mobile app (`apps/mobile/`):** Scaffolded Flutter project (`0.2.0+1`) with `AppConfig`, Dio `ApiClient`, `go_router`, theme, Arabic RTL default (`app_ar.arb`, `app_en.arb`), unit tests, and the `mobile` CI job (`dart format`, `flutter analyze --fatal-infos`, `flutter test`) (PR #125).
- **Pilot & Release prep (`docs/pilot/`):** Added AR/EN pilot consent text, Google Play internal testing setup, keystore backup instructions, decision table (`docs/pilot/README.md`, W3-19), and Day 7 checklist (`docs/pilot/week3_release.md`, W3-20) (PR #112).

**Remaining before Week 3 release (`docs/pilot/week3_release.md`):**
- [ ] Tag `v0.2.0` on `main` (W3-01) if required before `v0.3.0` (`release: week-2` PR #110 is merged on `main`, untagged)
- [ ] Merge Flutter feature screens (auth, courses, upload/chunks/summary, quiz, mastery, readiness, study plan) into `dev` and distribute staging APK via Firebase App Distribution (W3-08 to W3-10)
- [ ] Run live `--generate` evals for summaries and quizzes, Model B Gemini vs `v1` + `measure_worker.py` on the worker, and Model C `TOPICS_MODEL_VERSION=v1` for a full day on staging (W3-06, W3-16, W3-18)
- [ ] Record written decisions on Model A's release gate (W3-12) and iOS/TestFlight (W3-19)
- [ ] Complete pilot prep (20 students, signed consent, Google Play internal testing) and run manual QA on a real Android phone in AR and EN
- [ ] Merge `release: week-3` from `dev` to `main`, apply migrations + `*_MODEL_VERSION` updates to production, and tag `v0.3.0`

**Repo health (`dev`, checked 2026-12-13):** `pytest` `329 passed, 1 skipped` (Windows run excluding `ml_core/tests/test_speech_measure_worker.py`, which uses POSIX `resource` and runs on Linux CI) · `services/api/tests` `62 passed` · `ruff check .` and `ruff format --check .` clean.

### 7.4 Week 4 (next)

20-student pilot on Google Play internal testing (`0.3.0+n`, `config/prod.json`), monitoring real uploads, quizzes, study plans, and model quality on production.
