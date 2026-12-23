// End-to-end test of the whole student journey (deliverable 8): a new
// student opens the app, signs up, picks courses, sets exam dates and daily
// time, records a lecture in class, uploads it, waits while it is processed,
// reads the summary, takes the lecture's quiz and sees the plan change.
//
// It drives the real app (StudyCoachApp, its router, screens, providers and
// ApiClient over Dio) from a cold start. Only the edges are replaced: the
// backend answers in memory (fake_backend.dart), the microphone and phone
// storage are fakes, and phone notifications are recorded, not shown. CI
// runs it with the other Flutter tests and again as its own step.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/presentation/recording_controller.dart';

import '../core/notifications/fake_reminder_scheduler.dart';
import '../features/lectures/fake_lecture_recorder.dart';
import 'fake_backend.dart';

const String _lectureTitle = 'Lecture 6: Deadlocks';

void main() {
  late DateTime now;
  late FakeBackend backend;
  late FakeLectureRecorder recorder;

  setUp(() {
    now = DateTime(2026, 12, 23, 9);
    backend = FakeBackend(clock: () => now);
    recorder = FakeLectureRecorder()..store = FakeRecordingStore();
    // The microphone explainer has its own tests (record_screen_test).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'mic_permission_explained': true,
    });
  });

  Future<void> startApp(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1500, 3000)
      ..devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // No Supabase project: accounts live on the device.
          appConfigProvider.overrideWithValue(
            const AppConfig(
              flavor: 'test',
              apiBaseUrl: 'http://api.test',
              supabaseUrl: '',
              supabaseAnonKey: '',
            ),
          ),
          apiClientProvider.overrideWithValue(
            ApiClient(
              apiBaseUrl: 'http://api.test',
              httpClientAdapter: backend,
            ),
          ),
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
          lectureRecorderProvider.overrideWithValue(recorder),
          recordingStoreProvider.overrideWithValue(recorder.store!),
          recordingClockProvider.overrideWithValue(() => now),
        ],
        child: const StudyCoachApp(),
      ),
    );
    // The splash screen hands over to onboarding.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  int count(String call) => backend.calls.where((c) => c == call).length;

  testWidgets('a new student goes from sign-up to an updated study plan', (
    tester,
  ) async {
    await startApp(tester);

    // 1. Onboarding, in English.
    expect(find.text('Upload the lecture'), findsNothing); // Arabic first
    await tapText(tester, 'English');
    expect(find.text('Upload the lecture'), findsOneWidget);
    await tapText(tester, 'Skip');

    // 2. Sign up.
    await tapText(tester, 'Create account');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Omar Negm');
    await tester.enterText(fields.at(1), 'omar@example.com');
    await tester.enterText(fields.at(2), 'secret-pass-1');
    await tapText(tester, 'Create account');

    // 3. Setup: courses, exam dates, daily time.
    expect(find.text('Pick your courses'), findsOneWidget);
    await tester.tap(find.textContaining('Continue with 4 courses'));
    await tester.pumpAndSettle();
    for (var course = 1; course <= 4; course++) {
      expect(count('POST /courses/$course/join'), 1);
    }
    expect(find.text('Exam dates'), findsOneWidget);
    await tapText(tester, 'Continue');
    expect(find.text('Daily study time'), findsOneWidget);
    await tapText(tester, 'Start studying');

    // 4. Home: the coach greets the student by name.
    expect(find.text('Hi Omar'), findsOneWidget);

    // 5. Record a lecture in class for Operating Systems.
    await tapText(tester, 'My courses');
    await tester.tap(find.text('Operating Systems').first);
    await tester.pumpAndSettle();
    await tapText(tester, 'Record in app');
    await tester.tap(find.text('Start recording'));
    await tester.pump();
    await tester.pump();
    now = now.add(const Duration(minutes: 50));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('50:00'), findsOneWidget);
    await tester.tap(find.text('Stop and save'));
    await tester.pump();
    await tester.pump();
    await tapText(tester, 'Send for processing');

    // 6. Upload it.
    expect(find.text('c2_rec_20261223_090000.m4a'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Lecture 5 - Trees'),
      _lectureTitle,
    );
    await tester.pump();
    await tester.tap(find.text('Upload lecture').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(backend.uploadedBytes[_lectureTitle], 120000);
    expect(backend.uploadedQueries[_lectureTitle], <String, String>{
      'course_id': '2',
      'title': _lectureTitle,
      'source_type': 'audio',
    });
    // Uploaded is not ready: the screen says processing has started.
    expect(find.text('Lecture uploaded'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    // 7. The lecture screen tracks processing, then shows the summary.
    await tapText(tester, _lectureTitle);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    now = now.add(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('6 key points'), findsOneWidget);
    expect(count('GET /lectures/9001/summary'), greaterThanOrEqualTo(1));

    // 8. Take the lecture's quiz: five questions, one answer each.
    await tapText(tester, '5 questions');
    expect(find.text('Question 1 of 5'), findsOneWidget);
    for (final (index, choice) in <String>['C', 'B', 'B', 'B', 'B'].indexed) {
      if (index > 0) await tapText(tester, 'Next question');
      await tester.tap(find.text(choice));
      await tester.pump();
      await tapText(tester, 'Confirm answer');
    }
    expect(backend.attempts, hasLength(5));
    expect(backend.attempts.map((a) => a['question_id']), <int>[
      1001,
      1002,
      1003,
      1004,
      1005,
    ]);
    await tapText(tester, 'See result');
    expect(find.text('4/5'), findsOneWidget);
    expect(find.text('Plan updated'), findsOneWidget);

    // 9. Back home, the plan has today's tasks and the exam countdown.
    await tester.scrollUntilVisible(
      find.text('Back to chat'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, 'Back to chat');
    await tapText(tester, 'Plan');
    expect(find.text('Study plan'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Exam countdown'), findsOneWidget);
    expect(find.text('Plan updated'), findsOneWidget);

    // Every request the journey made has a route on the API.
    expect(backend.unknown, isEmpty);
  });
}
