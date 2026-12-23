import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';
import 'package:study_coach/features/lectures/presentation/record_screen.dart';
import 'package:study_coach/features/lectures/presentation/recording_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'fake_lecture_recorder.dart';

void main() {
  late FakeLectureRecorder recorder;
  late FakeRecordingStore store;
  late DateTime now;
  late List<String> opened;

  setUp(() {
    recorder = FakeLectureRecorder();
    store = FakeRecordingStore();
    recorder.store = store;
    now = DateTime(2026, 12, 23, 9);
    opened = <String>[];
    // The microphone was already explained once; see the explainer tests.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'mic_permission_explained': true,
    });
  });

  Future<void> pumpScreen(WidgetTester tester, Locale locale) async {
    final router = GoRouter(
      initialLocation: '/record?course=1',
      routes: <RouteBase>[
        GoRoute(
          path: '/record',
          builder: (context, state) => const RecordScreen(initialCourseId: 1),
        ),
        GoRoute(
          path: '/upload',
          builder: (context, state) {
            opened.add(state.uri.toString());
            return const Scaffold(body: Text('upload'));
          },
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          lectureRecorderProvider.overrideWithValue(recorder),
          recordingStoreProvider.overrideWithValue(store),
          recordingClockProvider.overrideWithValue(() => now),
          coursesProvider.overrideWith(
            (ref) async => const <Course>[
              Course(
                id: 1,
                code: 'DS',
                name: 'Data Structures',
                nameAr: 'هياكل البيانات',
              ),
            ],
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('records, pauses, stops and hands the file to upload', (
    tester,
  ) async {
    await pumpScreen(tester, const Locale('en'));
    expect(find.text('Ready to record'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.byType(LevelMeter), findsOneWidget);

    await tester.tap(find.text('Start recording'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recording'), findsOneWidget);
    expect(recorder.notice?.title, 'Recording your lecture');

    now = now.add(const Duration(minutes: 1, seconds: 5));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('1:05'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);

    await tester.tap(find.text('Stop and save'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Saved on your phone'), findsOneWidget);

    await tester.tap(find.text('Send for processing'));
    await tester.pumpAndSettle();
    expect(opened.single, startsWith('/upload?course=1&recording='));
    final path = Uri.parse(opened.single).queryParameters['recording'];
    expect(path, endsWith(recordingFileName(1, DateTime(2026, 12, 23, 9))));
  });

  testWidgets('the first time, explains the microphone before asking', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpScreen(tester, const Locale('en'));

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(find.text('Allow the microphone'), findsOneWidget);
    expect(find.textContaining('records the lecture'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recording'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('mic_permission_explained'), isTrue);
  });

  testWidgets('a refused microphone shows how to allow it', (tester) async {
    recorder.isAllowed = false;
    await pumpScreen(tester, const Locale('en'));

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(find.text('The microphone is off'), findsOneWidget);
    expect(find.textContaining('Permissions, Microphone'), findsOneWidget);

    recorder.isAllowed = true;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Recording'), findsOneWidget);
  });

  testWidgets('reads in Arabic, right to left', (tester) async {
    await pumpScreen(tester, const Locale('ar'));
    expect(find.text('سجّل محاضرة'), findsOneWidget);
    expect(find.text('ابدأ التسجيل'), findsOneWidget);
    final context = tester.element(find.byType(RecordScreen));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('lists recordings that were not sent yet', (tester) async {
    store.files['/docs/lecture_recordings/c1_rec_20261222_100000.m4a'] =
        2400000;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpScreen(tester, const Locale('en'));
    await tester.pump();
    expect(find.text('Recordings not sent yet'), findsOneWidget);
    expect(find.textContaining('2.4 MB'), findsOneWidget);
  });
}
