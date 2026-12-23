# Mobile app (Flutter)

Android and iOS app for AI Study Coach. Owner: Omar Mustafa (frontend lead). App work starts in Week 2.

## Create the project (once, Week 2 Day 1)

From the repo root, with Flutter stable installed (`flutter --version`):

```bash
cd apps/mobile
flutter create --org com.studycoach --project-name study_coach --platforms android,ios .
flutter pub add flutter_riverpod go_router dio supabase_flutter freezed_annotation json_annotation intl
flutter pub add flutter_localizations --sdk=flutter
flutter pub add --dev build_runner freezed json_serializable very_good_analysis mocktail
```

Keep the `analysis_options.yaml` and `config/` already in this folder; `flutter create` won't overwrite them.

## Folder structure (feature-first)

```
apps/mobile/
├── lib/
│   ├── main.dart                     # reads the flavor config, starts the app
│   ├── app.dart                      # MaterialApp.router, theme, locales, RTL
│   ├── core/
│   │   ├── config/app_config.dart    # API_BASE_URL, SUPABASE_URL, SUPABASE_ANON_KEY from --dart-define
│   │   ├── network/api_client.dart   # the ONLY place that calls our API (dio)
│   │   ├── router/app_router.dart    # go_router routes
│   │   ├── theme/                    # colors, text styles, spacing
│   │   └── widgets/                  # shared widgets used by 2+ features
│   ├── features/
│   │   ├── auth/                     # sign up, log in
│   │   ├── courses/                  # course picker, course spaces, invite links
│   │   ├── lectures/                 # upload, summaries, flashcards
│   │   ├── quizzes/                  # quiz screens, attempts
│   │   ├── study_plan/               # daily plan, re-planning
│   │   └── readiness/                # readiness score per exam
│   │       ├── data/                 # API calls + JSON models (freezed / json_serializable)
│   │       ├── domain/               # plain Dart entities and logic
│   │       └── presentation/         # screens, widgets, Riverpod providers
│   └── l10n/
│       ├── app_ar.arb                # Arabic (default)
│       └── app_en.arb                # English
├── test/                             # mirrors lib/: unit + widget tests
├── integration_test/                 # sign up -> upload -> quiz -> plan
├── config/
│   ├── dev.json.example              # copy to dev.json / staging.json / prod.json (git-ignored)
└── analysis_options.yaml
```

## Run it

```bash
cp config/dev.json.example config/dev.json      # fill in dev values from Amr
flutter run --dart-define-from-file=config/dev.json
flutter analyze && flutter test
```

## Accounts (Supabase Auth)

Sign up, log in, log out and "forgot password" use Supabase Auth through
`lib/features/auth/data/auth_repository.dart`. The app holds only
`SUPABASE_URL` and the anon (publishable) key; the session is saved on the
phone, so the app opens signed in next time. A new account gets a `users` row
from the `on_auth_user_created` trigger (`db/migrations/0001_init.sql`), and
the name typed at sign-up is stored as `full_name` in the account's metadata.

| Config | Sign-in |
| --- | --- |
| `SUPABASE_URL` and `SUPABASE_ANON_KEY` set | Real accounts in Supabase. Wrong password, taken email and unconfirmed email show a message. |
| either one empty, or `DEMO_MODE=offline` | On this device only, any email and password; nothing is saved. |
| `DEMO_MODE=fallback` and Supabase unreachable | Signs in on this device only and says so in a snackbar. Wrong passwords still fail. |

Choosing courses in setup joins them on the server (`POST /courses/{id}/join`),
because the API shows a course's topics, lectures and plan only to members.
Logging in restores the joined courses from `GET /courses` (`is_member`).

## Class invite links

On a course, the "invite classmates" button shows the course's invite code and
shares a message with the link and the code (`share_plus`). Opening
`studycoach://app/join/<code>` routes to `/join/<code>` (Android intent filter
in `AndroidManifest.xml`, iOS `CFBundleURLTypes` in `Info.plist`), which shows
the course and joins it. A student who isn't signed in signs in first and
comes back to the invite. "Join with a code" (`/join`) takes the code or a
pasted link, for chat apps that don't make a `studycoach://` link tappable.
An https invite link (`INVITE_LINK_BASE` on the server) needs a domain that
serves `assetlinks.json` and `apple-app-site-association`, plus an
`autoVerify` intent filter and the Associated Domains entitlement.

Test a link on a device or emulator:

```sh
adb shell am start -a android.intent.action.VIEW -d "studycoach://app/join/K7QM2XPA"
xcrun simctl openurl booted "studycoach://app/join/K7QM2XPA"
```

If "Confirm email" is on in the Supabase project (Authentication -> Sign In /
Providers -> Email), sign-up asks the user to open the link before logging in.

## Demo mode (temporary, for the final review and showcase week)

Demo mode keeps every flow tappable when the API or a model is slow, down or
not finished. It is a config switch, off by default, and all of it lives in
`lib/core/demo/` so it can be deleted in one go.

```bash
cp config/demo.json.example config/demo.json
flutter run --dart-define-from-file=config/demo.json
```

| `DEMO_MODE` | What happens |
| --- | --- |
| `off` (default) | Real API only; errors reach the screens. |
| `fallback` | Try the real API first. A 4xx answer (e.g. no summary yet) simulates only that call. If it takes longer than `DEMO_API_TIMEOUT_MS` (default 4000) or fails, show simulated data. After a failure, the app skips the API for 60 s so a dead backend costs one wait, not one per screen. |
| `offline` | Never call the API. Every response is simulated. Use this if there is no network at the venue. |

While demo mode is on, a corner ribbon says **تجريبي / DEMO**. It turns red once
any simulated response has been shown. Each simulated response is also logged
under `study_coach.demo`.

### How features use it

Feature repositories call `studyCoachApiProvider` (`lib/core/network/study_coach_api.dart`).
It returns the API's snake_case JSON, so `Api<Name>Repository` parses it with
the same freezed `fromJson` as everything else, and screens never know whether
the data was live or simulated. The `Fake<Name>Repository` classes stay as they
are for widget tests.

### What is live and what is simulated

Tell reviewers which parts are simulated. In `fallback` mode, anything the API
answers in time is live. The simulated side (`lib/core/demo/demo_store.dart`,
`demo_data.dart`) works like this:

| Piece | Simulated behaviour |
| --- | --- |
| Courses, topics | Four sample courses (Data Structures, Operating Systems, AI & ML, Embedded Systems). |
| Lecture list | `GET /lectures?course_id=`; simulated only when the API fails. A new account has no lectures until one is uploaded. |
| Upload | Accepts the file, then the lecture goes pending → processing (after 4 s) → done (after 14 s). Nothing is transcribed. |
| Transcript (model B) | `GET /lectures/{id}/chunks`; when the API fails, a hand-written Egyptian Arabic/English sample for "Lecture 3: Binary Search Trees". |
| Summary | Six hand-written points for the same lecture, shown for every finished lecture. |
| Quiz | Five hand-written questions, graded on the device. |
| Mastery (model A) | Smoothed accuracy, `(correct + 1) / (answered + 2)`, not the trained model. |
| Readiness | Same rule as `ml_core/knowledge/readiness.py`; Data Structures starts with **no score yet** (`score: null`), Operating Systems has seeded answers. |
| Invite codes | Offline mode only: `DEMO` plus the course id. In fallback mode invites always use the API, so a classmate never gets a made-up code. |
| Study plan | Same ordering and actions as `ml_core/knowledge/study_plan.py` with `ml/knowledge/configs/study_plan.yaml` values. |

None of the sample content came from a real student or a real recording.

### Removing it

As each real piece becomes reliable, delete its simulated method. When none
are left: delete `lib/core/demo/`, `config/demo.json.example`, the
`DEMO_*` fields in `app_config.dart`, the `builder:` line in `app.dart`, the
`demoBannerLabel` strings, and replace each `fallback.run(...)` in
`study_coach_api.dart` with its `live:` call.

Full code and deployment rules: root `README.md`, sections 3.7 and 5.
