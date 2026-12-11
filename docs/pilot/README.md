# Week 4 Pilot Prep Pack (W3-19, #108)

Owner: Omar Negm. Due Day 5 (Sun 2026-12-13). Done when every decision below is posted in the team chat and every checklist item is verified before the Week 4 20-student pilot starts.

---

## 1. The 20 Pilot Students & Data Hygiene

- [ ] 20 students named across the pilot courses, each with an Android phone (Android 8.0+ / API 26+).
- [ ] Record **only** in Omar's private, encrypted sheet (never in Git, issues, or team chats):
  - Student full name
  - Enrolled pilot course(s)
  - Primary phone OS (`Android` vs. `iOS`)
  - Google account email used for Google Play Internal Testing / Firebase App Distribution
  - Signed consent date
- [ ] Count how many prospective pilot students use an iPhone — this drives the **iOS / TestFlight decision matrix** in Section 5.
- [ ] Verify each student signs the Consent & Privacy Notice (Section 2) **before** receiving the opt-in link.

> **Privacy invariant (`CLAUDE.md`):** Research telemetry (`quiz_attempts`, `topic_mastery`, `study_plan_items`) stores hashed/UUID user identifiers only. Professor names are never stored in datasets, logs, or Git (`P1`, `P2`, …).

---

## 2. Bilingual Student Consent & Privacy Notice (Arabic & English)

Provide both languages to every pilot participant; the student fills in and signs one copy. Replace bracketed placeholders (`[...]`) before printing or hosting as the Play Console privacy policy page.

### أ. النسخة العربية — إقرار الموافقة وإشعار الخصوصية

> **تجربة تطبيق AI Study Coach (مدرب المذاكرة الذكي) — موافقة مستنيرة وإشعار خصوصية**
>
> ندعوك للمشاركة في التجربة الميدانية لتطبيق **AI Study Coach**، وهو تطبيق جامعي ذكي للمذاكرة يطوّره فريق بحثي من الطلاب في **[اسم الجامعة / الكلية]**، خلال الفترة من **[تاريخ البداية]** إلى **[تاريخ النهاية]**.
>
> **1. طبيعة المشاركة:**
> ستقوم بتثبيت نسخة تجريبية من التطبيق (`v0.3.0`)، والانضمام إلى مقرراتك الدراسية، ورفع ملفات المحاضرات (PDF أو شرائح عرض أو تسجيلات صوتية مسموح بها)، وقراءة الملخصات الموثّقة، وحل اختبارات قصيرة، ومراجعة مؤشرات إتقان الموضوعات والاستعداد للامتحان وخطة المذاكرة الديناميكية.
>
> **2. البيانات التي نجمعها (رفع المحاضرات وبيانات التعلّم المجهّلة):**
> - **بيانات الحساب:** عنوان البريد الإلكتروني فقط لإنشاء الجلسة وتسجيل الدخول عبر خدمة Supabase Auth المحمية بسياسات أمان الصفوف (RLS).
> - **محتوى المحاضرات المرفوعة:** ملفات PDF أو الشرائح أو التسجيلات الصوتية التي ترفعها والنصوص المستخرجة منها والمصنّفة حسب موضوعات المقرر.
> - **قياسات الاختبارات والإتقان (Telemetry):** إجاباتك في الاختبارات القصيرة، وزمن الاستجابة بالملي ثانية، وعدد المحاولات، وتقديرات إتقان الموضوعات (`0–100%`)، ودرجة الاستعداد للامتحان، وأولويات خطة المذاكرة.
> - **ما لا نجمعه أبدًا:** لا يطلب التطبيق ولا يجمع جهات الاتصال، أو الموقع الجغرافي، أو الصور الشخصية، أو أي ملفات أخرى على هاتفك غير الملف الذي تختاره بنفسك للرفع.
>
> **3. كيفية معالجة البيانات وحماية الهوية:**
> - تُعالَج الملفات حصريًا على خوادمنا المؤمّنة؛ ويُرسَل النص المستخرج فقط من الخادم إلى خدمة Google Gemini لتوليد الملخصات الموثّقة ومسودات الأسئلة (لا يتصل التطبيق بأي نموذج ذكاء اصطناعي مباشرةً).
> - تُفصَل هويتك الشخصية عن التحليلات البحثية باستخدام معرّفات مشفّرة (Hashed / Anonymized IDs)، ولا يظهر اسمك أو بريدك الإلكتروني في أي تقارير أو مجموعات بيانات تدريبية.
> - **ضوابط التسجيلات الصوتية:** يُحظر رفع أي تسجيل صوتي لمحاضرة إلا بعد الحصول على إذن صريح من المحاضر، ويُرمَّز المحاضرون في سجلات البحث بالرموز (`P1`, `P2`, …) دون ذكر أسماء.
>
> **4. حقوقك وحذف البيانات (Data Deletion Rights):**
> - المشاركة تطوعية بالكامل، ولن تؤثر مشاركتك أو انسحابك بأي شكل على درجاتك الأكاديمية الرسمية.
> - يحق لك الانسحاب في أي وقت وطلب **الحذف الكامل والنهائي** لحسابك وجميع الملفات التي رفعتها وسجلات اختباراتك وإتقانك عن طريق إرسال رسالة إلى **[بريد التواصل الرسمي]**، ويلتزم الفريق بتنفيذ الحذف الكامل من قاعدة البيانات والتخزين السحابي خلال **7 أيام** كحد أقصى وتأكيد ذلك لك كتابيًا.
>
> **5. تنبيه النسخة التجريبية:**
> هذا التطبيق في مرحلة الاختبار التجريبي وقد تظهر به بعض الأخطاء التقنية؛ كما أن درجات الإتقان والاستعداد للامتحان هي مؤشرات إرشادية للمذاكرة فقط وليست تقييمًا أكاديميًا رسميًا.
>
> أقر بأنني قرأت هذا الإشعار وفهمت بنوده وأوافق طوعًا على المشاركة في التجربة.
>
> **الاسم:** ______________________ &emsp; **التوقيع:** ______________________ &emsp; **التاريخ:** ____ / ____ / 2026

---

### B. English Version — Informed Consent & Privacy Notice

> **AI Study Coach Pilot Study — Informed Consent & Privacy Notice**
>
> You are invited to participate in the Week 4 pilot evaluation of **AI Study Coach**, an AI-assisted study application developed by an engineering team at **[University / Faculty Name]**, running from **[Start Date]** to **[End Date]**.
>
> **1. What Participation Involves:**
> You will install a pilot build of the mobile app (`v0.3.0`), join your enrolled courses, upload lecture materials (PDFs, slides, or permitted lecture recordings), review grounded summaries, take short topic quizzes, and inspect your topic mastery, exam readiness, and dynamic study plan in Arabic or English.
>
> **2. Data We Collect (Lecture Uploads & Anonymized Learning Telemetry):**
> - **Account Authentication:** Your email address solely to authenticate your session via Supabase Auth protected by Row Level Security (RLS).
> - **Uploaded Lecture Content:** Lecture PDFs, slide decks, or audio files you explicitly select for upload, together with extracted text chunks and syllabus topic tags.
> - **Anonymized Quiz & Mastery Telemetry:** Quiz question responses, response durations (ms), attempt counts, computed topic mastery estimates (`0–100%`), exam readiness coverage/scores, and generated study-plan activities.
> - **What We Never Collect:** We do **not** access or collect your contacts, GPS/location, camera roll, microphone in the background, or any device files outside the file you explicitly pick.
>
> **3. How Data Is Processed & De-Identified:**
> - All ML inference and LLM calls run strictly on our backend worker; extracted lecture text is sent server-side to Google Gemini solely to generate grounded summaries and draft quiz questions.
> - Research evaluations and model metrics reference **hashed/anonymized user IDs only**. Your name and email never appear in datasets, model cards, or reports.
> - **Audio Recording Rule:** Only upload a lecture audio recording if the lecturer has granted explicit permission. Instructors are anonymized as `P1`, `P2`, etc.
>
> **4. Voluntary Participation & Data Deletion Rights:**
> - Participation is 100% voluntary and has zero impact on your university grades or academic standing.
> - You may stop using the app at any time and request **complete deletion** of your account, uploaded files, and quiz/mastery telemetry by emailing **[Contact Email]**. All associated records and private Storage objects will be permanently deleted within **7 calendar days**, with written confirmation sent back to you.
>
> **5. Beta Software Disclaimer:**
> This is pre-release pilot software that may contain bugs. Mastery and exam readiness percentages are study estimates only, not official academic grades.
>
> I have read and understood this notice and voluntarily consent to take part in the pilot.
>
> **Name:** ______________________ &emsp; **Signature:** ______________________ &emsp; **Date:** 2026-____-____

> **Pre-print compliance check:** Confirm wording with faculty / student-affairs advisor if required by university policy, and keep aligned with Egypt's Personal Data Protection Law No. 151 of 2020. (Draft operational notice, not formal legal counsel.)

---

## 3. Google Play Console Internal Testing & Staging Distribution Checklist

### A. Quick Staging Verification Build (Firebase App Distribution — `0.3.0+1`)
1. Copy `apps/mobile/config/staging.json.example` to `apps/mobile/config/staging.json` (gitignored) and populate `API_BASE_URL`, `SUPABASE_URL`, and the public `SUPABASE_ANON_KEY`.
2. Build and verify the signed staging APK (`0.3.0+1`):
   ```bash
   cd apps/mobile
   flutter pub get
   dart run build_runner build
   flutter analyze --fatal-infos
   flutter test
   flutter build apk --release --dart-define-from-file=config/staging.json
   ```
3. Distribute `build/app/outputs/flutter-apk/app-release.apk` to QA (Hager, W3-11) via Firebase App Distribution and verify on a physical Android phone in both **Arabic (RTL)** and **English (LTR)**.

### B. Google Play Console Internal Testing Track (20 Pilot Students)
- [ ] **Step 1 — Developer Account & App Entry:** Open [Google Play Console](https://play.google.com/console) -> **Create app** -> App name: `AI Study Coach`, Default language: **Arabic (`ar`)** (add **English (`en-US`)** translation), Type: `App`, Pricing: `Free`. Complete the one-time \$25 account registration if not already active.
- [ ] **Step 2 — App Content & Data Safety Form:**
  - **Privacy Policy URL:** Host Section 2 (Arabic + English Privacy Notice) on a public HTTPS page (e.g., GitHub Pages) and submit the URL.
  - **Data Safety Questionnaire:**
    - *Personal info -> Email address:* Collected, required for account authentication, not shared for advertising.
    - *Files and docs / Audio files:* Collected when user uploads lecture PDFs/slides/audio, used for app functionality.
    - *App activity -> In-app quiz interactions:* Collected for personalized mastery & study plan.
    - *Security practices:* Data encrypted in transit (**Yes** — HTTPS/TLS); Users can request that data be deleted (**Yes** — 7-day deletion email workflow).
  - **Target Audience & Content Rating:** Target age `18+` (university students); complete IARC rating questionnaire; declare **App Access** (provide one dedicated demo test account credentials for Google reviewers).
- [ ] **Step 3 — Internal Testing Track & Testers List:**
  - Navigate to **Testing -> Internal testing -> Create new track / release**.
  - Under **Testers**, create email list `week4-pilot-cohort` containing the 20 pilot students' Google Play account emails (Internal Testing supports up to 100 testers with instant availability and no multi-day Play review wait).
- [ ] **Step 4 — Upload Production Pilot Bundle (`0.3.0+n`):**
  - Keep **Play App Signing** enabled.
  - Build the production `.aab` signed with the upload keystore:
    ```bash
    cd apps/mobile
    flutter build appbundle --release --dart-define-from-file=config/prod.json
    ```
  - Upload `build/app/outputs/bundle/release/app-release.aab` to the Internal Testing release, save, and roll out.
- [ ] **Step 5 — Opt-In Verification:** Copy the **How testers join your test** opt-in link from Play Console, test installation end-to-end on one real student Android device, then distribute to signed-consent students.

---

## 4. Android Upload Keystore Generation & Secure Backup Checklist

`apps/mobile/android/key.properties` and `*.jks` / `*.keystore` are strictly gitignored (`.gitignore` lines 40–42). Losing the upload keystore blocks Play Console updates until Google completes a manual key reset (several business days).

- [ ] **Generate the upload keystore once (outside tracked files):**
  ```bash
  keytool -genkey -v \
    -keystore upload-keystore.jks \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -alias upload
  ```
- [ ] **Configure local signing (never committed):**
  Copy `apps/mobile/android/key.properties.example` to `apps/mobile/android/key.properties` and set `storePassword`, `keyPassword`, `keyAlias=upload`, and `storeFile` pointing to `upload-keystore.jks`.
- [ ] **Primary Vault Backup:** Store `upload-keystore.jks`, `storePassword`, `keyPassword`, and `keyAlias` in a dedicated password manager vault entry (Bitwarden / 1Password) owned by **Omar Negm**.
- [ ] **Secondary Offline Backup:** Save a second encrypted copy of `upload-keystore.jks` on an offline USB drive or private encrypted cloud vault accessible only to Omar Negm (and designated backup lead Amr if approved).
- [ ] **Record Non-Secret Fingerprints:** Run `keytool -list -v -keystore upload-keystore.jks -alias upload` and record the **SHA-1** and **SHA-256** certificate fingerprints in the team's release notes for Play App Signing / Supabase verification.

---

## 5. Android-Only vs. iOS / TestFlight (\$99/year) Decision Matrix (For Omar Negm)

| Criterion | Option A: Android-Only Pilot (Week 4) | Option B: Android + iOS TestFlight Now |
| --- | --- | --- |
| **Direct Cost** | **\$0 incremental** (Play Console \$25 is one-time) | **+\$99 / year** Apple Developer Program fee |
| **Approval & Review Lead Time** | **Instant (~10 min)** on Play Internal Testing & Firebase App Distribution | **24–72 hours** Apple account identity check + **24–48 hours** Beta App Review on first external TestFlight build |
| **Build Infrastructure Needed** | Runs from any Windows/Linux machine or `ubuntu-latest` CI | Requires **macOS + Xcode 16 + CocoaPods** (local Mac or paid/slower `macos-latest` GitHub Actions runner) |
| **Signing & Provisioning Effort** | Single `upload-keystore.jks` + Play App Signing | Apple Distribution Certificate, App ID, Provisioning Profiles, App Store Connect API key |
| **Risk to Week 4 Pilot Start Date** | **Low** — zero external review bottleneck | **Medium–High** — Apple account verification or first Beta App Review rejection can slip Day 1 of Week 4 |
| **Student Coverage Impact** | Covers 100% of Android students immediately; iPhone students deferred 1 week or paired on shared device | Covers iPhone students directly on personal devices |

### Decision Rule & Final Sign-Off Table

- **Recommended Threshold Rule:**
  - **If `< 4` of the 20 pilot students (`< 20%`) use iPhones:** Choose **Option A (Android-Only for Week 4)**. Recruit 20 Android students for Week 4 and log interested iPhone students as a **Week 5 expansion cohort** once core pilot UX/ML feedback stabilizes.
  - **If `>= 4` of the 20 pilot students (`>= 20%`) use iPhones and cannot swap:** Choose **Option B**, enroll in Apple Developer Program immediately on **Day 5**, and trigger iOS archive builds on `macos-latest` CI so Beta App Review finishes before Week 4 Day 1.

| Decision | Options | Recommendation / Status |
| --- | --- | --- |
| **iOS / TestFlight** | Pay \$99/year now vs. Android-only Week 4 pilot | **Android-only** unless `4+` of the 20 pilot students use iPhones; defer iOS to Week 5 cohort |
| **Model A gate (W3-12)** | Keep PFA AUC `0.7340` bar vs. "beats stub on AUC, log-loss & calibration" | Decide on Hager's W3-12 memo and record in `ml/knowledge/model_card.md` |
| **Study-plan scope** | Rule-based plan this week vs. Week 4 | **Merged in `#89`** (`ml_core/knowledge/study_plan.py`) and wired in Flutter `W3-10` |
| **App staffing** | Mariam (`W3-09`) & Hager (`W3-11`) on app screens Days 3–7 | Confirm in team chat |
