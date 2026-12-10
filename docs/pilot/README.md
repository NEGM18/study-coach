# Week 4 pilot prep (W3-19, #108)

Owner: Omar Negm. Due Day 5 (Sun 2026-12-13). Done when every decision below is posted in the team chat
and the boxes are ticked.

## 1. The 20 students

- [ ] 20 students named across the 3 pilot courses, each with an Android phone (Android 8+ is enough for a Flutter build)
- [ ] For each, record **only** in the private sheet (never in Git or a chat): name, course, phone OS, Google account email for Play testing
- [ ] Count how many use an iPhone: this drives the iOS decision in section 5
- [ ] Each student has signed the consent form in section 2 before getting the app

The app stores only a hashed user ID with quiz data; names stay in the private sheet (CLAUDE.md privacy rule).

## 2. Consent text

Give the student both languages; they sign one copy. Fill in the bracketed fields before printing.

### English

> **AI Study Coach pilot: consent to take part**
>
> You are invited to try AI Study Coach, a study app built by a student team at [university], from
> [start date] to [end date].
>
> **What you do.** Install a test version of the app on your Android phone, upload lecture slides or recordings
> for your courses, take short quizzes, and tell us what works and what doesn't.
>
> **What we collect.** Your email (to sign in), the files you upload, the text extracted from them, your quiz
> answers and how long they took, and the mastery and study-plan scores the app computes from them. We do not
> collect your contacts, location or other files on your phone.
>
> **How it is used.** Only to run the app and to improve it. Lecture text is sent to Google's Gemini service to
> write summaries and quiz questions. Research results are reported with hashed IDs only; your name never
> appears in our data or reports.
>
> **Recordings.** Only upload a recording if the lecturer gave permission. Professors appear in our data as P1,
> P2 and so on.
>
> **Your choice.** Taking part is voluntary and has no effect on your grades. You can stop at any time and ask
> us to delete your data by writing to [contact email]; we delete it within 7 days.
>
> **Test software.** This is a test version. It may have bugs, and its scores are estimates, not grades.
>
> I have read this and agree to take part.  Name: ________  Signature: ________  Date: ________

### العربية

> **تجربة تطبيق AI Study Coach: موافقة على المشاركة**
>
> ندعوك لتجربة تطبيق AI Study Coach، وهو تطبيق للمذاكرة يطوّره فريق من الطلاب في [الجامعة]، في الفترة من
> [تاريخ البداية] إلى [تاريخ النهاية].
>
> **دورك.** تثبّت نسخة تجريبية من التطبيق على هاتفك الأندرويد، وترفع شرائح أو تسجيلات المحاضرات الخاصة بموادك،
> وتحل اختبارات قصيرة، وتخبرنا بما ينجح وما لا ينجح.
>
> **البيانات التي نجمعها.** بريدك الإلكتروني (لتسجيل الدخول)، والملفات التي ترفعها، والنص المستخرج منها، وإجاباتك
> في الاختبارات والوقت الذي استغرقته، ودرجات الإتقان وخطة المذاكرة التي يحسبها التطبيق منها. لا نجمع جهات الاتصال
> أو الموقع أو أي ملفات أخرى على هاتفك.
>
> **استخدام البيانات.** لتشغيل التطبيق وتحسينه فقط. يُرسَل نص المحاضرات إلى خدمة Gemini من Google لكتابة الملخصات
> وأسئلة الاختبارات. تُعرض نتائج البحث بمعرّفات مشفّرة فقط، ولا يظهر اسمك في بياناتنا أو تقاريرنا.
>
> **التسجيلات.** لا ترفع تسجيلًا إلا بإذن من المحاضر. يظهر الأساتذة في بياناتنا بالرموز P1 وP2 وهكذا.
>
> **حرية الاختيار.** المشاركة تطوعية ولا تؤثر على درجاتك. يمكنك التوقف في أي وقت وطلب حذف بياناتك بمراسلة
> [بريد التواصل]، ونحذفها خلال 7 أيام.
>
> **نسخة تجريبية.** هذه نسخة تجريبية قد تحتوي على أخطاء، والدرجات فيها تقديرية وليست درجات رسمية.
>
> قرأت ما سبق وأوافق على المشاركة.  الاسم: ________  التوقيع: ________  التاريخ: ________

Before printing: check the text with the faculty (some universities need an ethics or student-affairs
sign-off for studies with students) and against Egypt's Personal Data Protection Law No. 151 of 2020. This
text is a draft, not legal advice.

## 3. Google Play internal testing

1. [Play Console](https://play.google.com/console) -> Create app: name "AI Study Coach", default language Arabic,
   App, Free. Pay the one-time $25 developer fee if the account is new.
2. App content: privacy policy URL (publish section 2's "What we collect" as a page), data safety form (email,
   files, app activity; encrypted in transit; deletion on request), target audience 18+.
3. Testing -> Internal testing -> Create track -> Testers: a Google Group or email list with the 20 students'
   Google accounts (up to 100 testers).
4. Upload the first `prod` App Bundle (`flutter build appbundle --dart-define-from-file=config/prod.json`),
   version `0.3.0+n`. Play App Signing is on by default: keep it on.
5. Send the opt-in link from the track page to the students.

- [ ] App created, track created, 20 testers added, opt-in link works on one student's phone

## 4. Upload keystore backup

The keystore and `key.properties` are never committed. Losing the upload key locks us out of updates
until Google resets it (days).

- [ ] Create it once: `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
- [ ] Store the `.jks` file and its passwords in a password manager entry (Bitwarden or 1Password) owned by Omar Negm
- [ ] Second copy on an encrypted USB drive or a private cloud folder that only Omar can open
- [ ] Note the certificate SHA-1 (`keytool -list -v -keystore upload-keystore.jks`) in the team chat; it isn't secret

## 5. Decisions to post

| Decision | Options | Recommendation |
| --- | --- | --- |
| iOS / TestFlight | Pay $99/year now and pilot on iOS too, or pilot Android-only | Android-only unless 4+ of the 20 use iPhones; record iPhone users as a Week 5 cohort |
| Model A gate (from W3-12) | Keep PFA AUC 0.7340 as the bar, or "beats stub on AUC, log-loss and calibration" | Decide on Hager's memo; record it in `ml/knowledge/model_card.md` |
| Study-plan scope | Rule-based plan this week, or wait for Week 4 | Already merged in #89 (rule-based); keep it |
| App staffing | Mariam and Hager on app screens Days 3–6 | Confirm in the team chat |
