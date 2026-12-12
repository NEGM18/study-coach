# Week 3 mobile QA

Study Coach 0.3.0 • Android 11 (API 30, x86_64 emulator) • December 13, 2026 • Flutter 3.50.3

## How to reproduce

Follow the [mobile setup](../../apps/mobile/README.md) and start an Android emulator. From `apps/mobile`, run the following.

```sh
flutter test
flutter test integration_test/app_flow_test.dart
```

The Android test runs twice. It starts in Arabic and switches to English for the second run. It uses the actual Flutter UI, router, providers and HTTP client with a test adapter, a synthetic student and an injected file picker. Both runs work offline. Widget tests also render 14 screens per language in light and dark mode in `build/previews/`.

For a live run, install the staging APK, sign in as a test student with one course and topics, and use only synthetic materials. Capture the empty plan and unassessed readiness first. Upload a PDF, wait for processing, read the tagged text and summary, then answer a question. Check the attempt count, score, topic coverage and plan after the worker finishes. Clean up the test account and its data.

## Redesigned Android build (0.3.0+2)

- Static analysis, all 60 Flutter tests and both Android integration runs passed locally. The integration runs used sample data on an Android 11 emulator.
- The staging APK used the debug signing fallback. Its v2 signature verified and it [opened in Arabic](week3/release-2-login.png) after installation. Live sign-in on this build, physical devices and iOS remain unverified.
- The 56 widget captures cover 14 screens in Arabic and English in both themes. The [home screen](week3/release-2-home.png), [focus timer](week3/release-2-timer.png) and [readiness dial](week3/release-2-progress.png) show sample course data.
- A full staging run still requires the course lecture list and tagged excerpt endpoints described below.

## Original pilot results (0.3.0+1)

- Formatting, static analysis, 38 Flutter tests, both Android integration runs and 67 API tests passed locally. GitHub Actions and its APK artifact remain unverified.
- Live checks used a temporary student, a three-topic course and a one-page PDF about queues. The existing routes ran on staging. The course lecture list and tagged excerpts ran on the local API against the staging database. These two GET routes still need deployment before a complete hosted run.
- The first summary request hit a transient provider HTTP 503. A fresh run produced a summary and question. The server graded an incorrect answer and stored one attempt. The worker wrote one mastery row and two plan entries totalling 30 minutes. Readiness changed from unassessed to 33% with one of three topics assessed. These numbers describe the synthetic student.
- Live screenshots came from separate captures. The capture harness timed out in teardown after writing the images. The data checks and device runs are independent of that harness.
- The 53.6 MB staging release used the debug signing fallback. Android verified its v2 signature. It installed, [launched in Arabic](week3/android-login.png), switched to English, validated blank fields and preserved the [sign-up form in landscape](week3/landscape.png). Live sign-in succeeded in the Flutter staging harness. Sign-in and session persistence on the installed release remain unverified. The temporary student, course and uploaded PDF were removed after testing.

[Courses](week3/courses.png) · [Topics](week3/topics.png) · [Summary](week3/summary.png) · [Tagged excerpts](week3/chunks.png) · [Grading](week3/grade.png)

| Screen | Before answering | After the worker ran |
| --- | --- | --- |
| Readiness | [No score, 0 of 3](week3/progress-before.png) | [33%, 1 of 3](week3/progress-after.png) |
| Plan | [Empty](week3/plan-before.png) | [Two tasks, 30 minutes](week3/plan-after.png) |

## Test matrix

This extends the [Week 2 checklist](week2_checklist.md) for the Week 3 API contract. **Device** means the Android flow passed using fixtures. **Widget** means a Flutter test passed. **Unit** means a controller or HTTP test passed. **Visual** denotes a rendered screenshot check. **Live** means a staging service or staging APK observation. **Pending** marks unchecked cases. A dash indicates the other locale applies. Unit and health checks are language independent.

## 0. Smoke test

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 0.1 | Start the app | Sign-in screen appears without an exception | Device | Device |
| 0.2 | Health endpoint | `GET /api/v1/health` returned `200 OK` in 634 ms | Live | Live |
| 0.3 | Layout direction | Arabic locale → entire app is RTL (text, icons, back arrow) | Device | — |
| 0.4 | Layout direction | English locale → entire app is LTR | — | Device |

## 1. Sign up

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 1.1 | Tap "Sign up" on the welcome screen | Sign-up form opens (name, email, password) | Device | Device |
| 1.2 | Submit registration without an email | Show the email validation error and prevent submission | Widget | Widget |
| 1.3 | Submit with an invalid email format | Reject the address locally before contacting the server | Widget | Widget |
| 1.4 | Submit with a password shorter than 8 characters | Reject the short password before contacting the server | Widget | Widget |
| 1.5 | Submit valid registration details | Open the course library if confirmed or request email verification | Widget | Widget |
| 1.6 | Try to sign up again with the same email | Show a localized warning when the provider reports an existing email | Widget | Widget |
| 1.7 | RTL check (AR only) | Form fields, labels and error messages are right-aligned and right-to-left | Visual | — |

## 2. Log in

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 2.1 | Return from registration to sign-in | Email and password fields appear | Device | Device |
| 2.2 | Submit with wrong password | Explain the problem and keep the sign-in form open | Widget | Widget |
| 2.3 | Sign in with valid credentials | Course library and account button appear | Device | Device |
| 2.4 | Force-close app and reopen | User is still logged in (session persists) | Pending | Pending |
| 2.5 | Log out | Clear the session and show the sign-in form | Widget | Widget |

## 3. Course selection / course list

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 3.1 | View course list | Enrolled courses appear | Device | Device |
| 3.2 | Tap a course | Course detail / topic list opens | Device | Device |
| 3.3 | Topic list not empty | At least one topic is shown for the selected course | Device | Device |
| 3.4 | RTL check (AR only) | Course names and topic rows align to the right | Visual | — |
| 3.5 | Long course name | Wrap text inside the cover | Widget | Widget |

## 4. Upload PDF lecture

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 4.1 | Choose a lecture file | Show the injected PDF on the upload screen | Device | Device |
| 4.2 | Upload a PDF within the limit | Send the original bytes with the PDF content type | Device | Device |
| 4.3 | Select a file > 50 MB | Reject the oversized file before uploading | Unit | Unit |
| 4.4 | Select an unsupported extension | Reject it with localized feedback | Widget | Widget |
| 4.5 | Open an existing lecture from the course | The status screen appears | Widget | Widget |
| 4.6 | Wait for processing | Poll pending and processing states, then display the summary | Device | Device |

## 5. Upload audio lecture

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 5.1 | Choose an M4A recording | Determine audio source type and MIME type | Unit | Unit |
| 5.2 | Submit the recording | Send raw audio bytes and course metadata | Unit | Unit |
| 5.3 | Worker transcribes (stub path) | Show at least one chunk when processing completes | Pending | Pending |
| 5.4 | Arabic lecture audio | Display the Arabic transcript right to left | Pending | Pending |
| 5.5 | English lecture audio | Display the English transcript left to right | Pending | Pending |

## 6. Topic-tagged chunks

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 6.1 | Open a processed lecture | List of chunks is shown (text snippets) | Device | Device |
| 6.2 | Each chunk has a topic tag | Topic name is displayed next to or below each chunk | Device | Device |
| 6.3 | Read the topic label | Resolve the predicted topic against the course topics | Device | Device |
| 6.4 | RTL check (AR only) | Chunk text and topic tags are right-aligned | Visual | — |
| 6.5 | Long chunk text | Keep the full text readable by scrolling | Pending | Pending |

## 7. Quiz attempt

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 7.1 | Start a quiz on a topic | Quiz screen opens with at least one question | Device | Device |
| 7.2 | Answer a question | Highlight the selection and enable the next step after grading | Device | Device |
| 7.3 | Finish the quiz | Show per-question grading followed by the total correct | Device | Device |
| 7.4 | Inspect the persisted attempt | One graded row for the submitted answer | Pending | Live |
| 7.5 | Arabic question text | Question and answers are right-to-left | Pending | — |
| 7.6 | English question text | Question and answers are left-to-right | — | Visual |
| 7.7 | Lose the first response | Retry exactly once with the same payload and attempt order | Unit | Unit |

## 8. Mastery / topic readiness

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 8.1 | View topic detail after a quiz | Mastery / readiness score (0–100 % or 0–1) is shown | Device | Device |
| 8.2 | Score changes after a second quiz | Use a new topic with the stub. Answer correctly and verify 67% mastery. Answer incorrectly and wait for 50%. | Pending | Pending |
| 8.3 | Open progress before attempting a quiz | Show the unassessed state and coverage without inventing a score | Widget | Widget |
| 8.4 | RTL check (AR only) | Score label and bar fill from right | Visual | — |
| 8.5 | API call latency | Mastery endpoint responds in < 2 s on a stable connection | Pending | Pending |

## 9. RTL and Arabic support

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 9.1 | Use the Arabic locale | All system strings (back button, date pickers, alerts) are in Arabic | Pending | Pending |
| 9.2 | Text input fields | Start the cursor at the right edge and type Arabic right to left | Pending | Pending |
| 9.3 | Numbers in Arabic locale | Display Western digits (0–9) consistently | Visual | Visual |
| 9.4 | Mixed AR/EN text | Arabic text is RTL, inline English words are LTR (bidirectional) | Visual | Visual |
| 9.5 | Swipe direction | In AR mode, forward navigation swipes left-to-right (RTL convention) | Pending | Pending |
| 9.6 | Icon mirroring | Navigation arrows and directional icons are mirrored in AR | Visual | Visual |
| 9.7 | Scrollbar position | Scrollbar appears on the left side in AR mode | Pending | Pending |

## 10. Regression / edge cases

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 10.1 | Sign in offline | Stay on sign-in and show a localized error | Widget | Widget |
| 10.2 | Session expires (token timeout) | Show the sign-in form when the current session is rejected | Pending | Pending |
| 10.3 | Very slow connection (throttle to 2G) | Keep a visible loading state and show any errors | Pending | Pending |
| 10.4 | Rotate during registration | Keep the registration form open with its three fields | Live | Pending |
| 10.5 | Back button during upload | Cancel the upload when the screen is disposed | Pending | Pending |

## 11. Summary, quiz, plan and readiness

| ID | Step | Expected | AR | EN |
| --- | --- | --- | --- | --- |
| 11.1 | Wait for a summary | The ready lecture displays its summary and linked source | Device | Device |
| 11.2 | Return 404 for the summary | A pending message and retry action appear | Widget | Widget |
| 11.3 | Return 500 on summary retry | A recoverable failure appears | Widget | Widget |
| 11.4 | Open a quiz without questions | A localized empty state appears | Widget | Widget |
| 11.5 | Answer a question | Submit a zero-based selection and display the server grade | Device | Device |
| 11.6 | Open the plan before a quiz | Empty state explains how to get started | Widget | Widget |
| 11.7 | Open the plan after a quiz | Show ordered topics, actions and minutes | Device | Device |
| 11.8 | Pull down on the plan | Refetch the latest plan | Widget | Widget |
| 11.9 | Restrict exam scope | Send only selected topics using repeated topic_ids parameters | Widget | Widget |
| 11.10 | Open progress after grading | Display readiness, coverage and topic mastery | Device | Device |
| 11.11 | Simulate processing failure | Show a failed state and offer a new upload | Widget | Widget |
| 11.12 | Use large text, dark mode and reduced motion | Library, progress and plan work at 320×640 and 812×375 | Widget | Widget |

## Before distribution

Deploy the lecture routes from this branch. Repeat the live flow using only the hosted API. Verify the workflow artifact and the signing configuration before sharing the APK. Native picker, live audio transcription, physical Android hardware and iOS still need hands-on checks. Record a reproducible blocker with the build, locale, device, steps and sanitized evidence.
