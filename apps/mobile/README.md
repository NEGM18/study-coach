# Study Coach mobile

Flutter student app for Android and iOS. Arabic is the initial language. Switch to English in the top bar. The Android pilot uses the same API and Supabase project as the selected environment. Supabase handles identity and session storage. All course and learner data flows through the Study Coach API.

## Run locally

Use Flutter stable with Dart 3.14.3 or later, Android SDK 36 and JDK 21. Run these commands from `apps/mobile`.

```sh
flutter pub get
flutter gen-l10n
dart run build_runner build
cp config/dev.json.example config/dev.json
```

Fill the ignored JSON file with the matching public app settings. Use `API_BASE_URL` for the API origin, `SUPABASE_URL` for the project URL, `SUPABASE_ANON_KEY` for the publishable or anonymous key and `FLAVOR` for `dev`, `staging` or `prod`. A trailing `/api/v1` is also accepted. The Android emulator reaches a local development server at `http://10.0.2.2:8000`. Cleartext development traffic is enabled only in the Android debug manifest. Use HTTPS for staging and production.

```sh
flutter run --dart-define-from-file=config/dev.json
flutter run --dart-define-from-file=config/staging.json
```

An account needs course membership to open its topics and lectures. Configure the API and worker using [the API guide](../../services/api/README.md) and [worker guide](../../services/worker/README.md). Deploy the lecture listing and chunk routes on the target API before distributing the app. The worker produces summary, questions and study-plan updates asynchronously.

## Verify

```sh
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze --fatal-infos
flutter test
flutter test integration_test/app_flow_test.dart
```

The final command requires a connected device or running emulator. It uses a fake HTTP adapter, account and file picker. It needs no credentials or network. Widget tests save 14 screens in Arabic and English for both themes to `build/previews` using sample data. See [the QA checklist](../../docs/qa/week3_checklist.md) for live checks and their results.

## Staging builds

[Staging APK](../../.github/workflows/mobile-apk.yml) runs on pushes to `dev` and by manual dispatch. Download the `study-coach-staging-<run number>` artifact from the workflow run. Its app version is `0.3.0` with the workflow run number as build number.

| Use | GitHub Actions secret names |
| --- | --- |
| Required public app configuration | `MOBILE_STAGING_CONFIG_JSON` |
| Signing, all four together | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD` |
| Optional Firebase distribution | `FIREBASE_APP_ID`, `FIREBASE_SERVICE_ACCOUNT_JSON`, `FIREBASE_GROUPS` |

The workflow decodes the keystore to a temporary file and provides `ANDROID_KEYSTORE_PATH` to Gradle. With all signing values absent, Gradle uses a debug key for testing. Partial signing configuration fails. A debug-signed build on a different runner may require uninstalling the old build before testing. Keep service-role keys, Gemini credentials, keystores and signing passwords out of the application and Git.

## Design and code

The home screen remembers the last enrolled course on this device for each student. It offers a timed task from the plan, the latest ready lecture or a first upload. The focus timer uses a local deadline and makes no changes to grades.

The original owl and course illustrations are bundled in the app. The book mark, orbit and readiness dial are drawn in Flutter. Plus Jakarta Sans and Alexandria are bundled for offline Latin and Arabic text, with their SIL Open Font Licenses in `assets/fonts`. Use the semantic colors from the light and dark themes and directional layouts. Only the translated ARB sources and model definitions are versioned. Regenerate the localization and JSON files after editing those sources.

- `lib/core` contains the API client, configuration, routing, theme and shared widgets.
- `lib/features` groups authentication, courses, lectures, quizzes, readiness and study plans.
- `test` covers the HTTP contract, form validation, accessibility, asynchronous states and full user flow.
- `integration_test` runs the same flow on a device.
