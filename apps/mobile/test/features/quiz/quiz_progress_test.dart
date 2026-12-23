import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/quiz/data/quiz_progress_store.dart';
import 'package:study_coach/features/quiz/domain/quiz_progress.dart';
import 'package:study_coach/features/quiz/presentation/quiz_screens.dart';
import 'package:study_coach/features/quiz/presentation/unfinished_quizzes.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

QuizProgress _progress({
  int nextIndex = 2,
  List<int> ids = const <int>[1001, 1002],
  DateTime? savedAt,
}) => QuizProgress(
  lectureId: demoLectureId,
  courseId: 1,
  lectureTitle: 'Lecture 3: Binary Search Trees',
  questionCount: 5,
  nextIndex: nextIndex,
  answers: <SavedAnswer>[
    for (final id in ids)
      SavedAnswer(questionId: id, selected: 2, isCorrect: id == 1001),
  ],
  elapsed: const Duration(seconds: 95),
  savedAt: savedAt ?? DateTime.now(),
);

StudyCoachApi _offlineApi() => StudyCoachApi(
  client: ApiClient(apiBaseUrl: 'http://10.0.2.2:8000'),
  store: DemoStore(),
  fallback: DemoFallback(
    mode: DemoMode.offline,
    liveTimeout: const Duration(milliseconds: 50),
    offlineDelay: Duration.zero,
  ),
);

Widget _app(String start) {
  final router = GoRouter(
    initialLocation: start,
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(
          body: Column(children: <Widget>[Text('home'), UnfinishedQuizzes()]),
        ),
      ),
      GoRoute(
        path: '/quiz/:lectureId',
        builder: (context, state) => QuizScreen(
          lectureId: int.parse(state.pathParameters['lectureId']!),
          courseId: 1,
        ),
      ),
    ],
  );
  return ProviderScope(
    overrides: [studyCoachApiProvider.overrideWithValue(_offlineApi())],
    child: MaterialApp.router(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('QuizProgress', () {
    test('round-trips through JSON and builds the resume route', () {
      final progress = _progress();
      final back = QuizProgress.fromJson(progress.toJson());
      expect(back?.nextIndex, 2);
      expect(back?.answers.map((a) => a.questionId), <int>[1001, 1002]);
      expect(back?.elapsed, const Duration(seconds: 95));
      expect(back?.route, '/quiz/$demoLectureId?course=1');
      expect(QuizProgress.fromJson('broken'), isNull);
      expect(QuizProgress.fromJson(<String, Object?>{'lecture_id': 1}), isNull);
    });

    test('fits only the same questions with one still to answer', () {
      final progress = _progress();
      expect(progress.fits(<int>[1001, 1002, 1003]), isTrue);
      expect(progress.fits(<int>[1002, 1001, 1003]), isFalse);
      expect(progress.fits(<int>[1001, 1002]), isFalse);
      expect(_progress(nextIndex: 1).fits(<int>[1001, 1002, 1003]), isFalse);
    });
  });

  group('QuizProgressStore', () {
    test('saves, lists newest first, clears and drops old progress', () async {
      const store = QuizProgressStore();
      final now = DateTime(2026, 12, 23, 12);
      await store.save(_progress(savedAt: now));
      expect((await store.load(demoLectureId, now: now))?.nextIndex, 2);
      expect(await store.all(now: now), hasLength(1));
      final later = now.add(const Duration(days: 15));
      expect(await store.load(demoLectureId, now: later), isNull);
      await store.save(_progress(savedAt: now));
      await store.clear(demoLectureId);
      expect(await store.all(now: now), isEmpty);
    });
  });

  group('QuizScreen', () {
    testWidgets('resumes a saved quiz at the next question', (tester) async {
      await const QuizProgressStore().save(_progress());
      await tester.pumpWidget(_app('/quiz/$demoLectureId'));
      await tester.pumpAndSettle();
      expect(find.text('Picked up where you left off'), findsOneWidget);
      expect(find.text('Question 3 of 5'), findsOneWidget);
      expect(find.text(demoQuestions[2].stem), findsOneWidget);
    });

    testWidgets('start over goes back to question 1 and forgets progress', (
      tester,
    ) async {
      await const QuizProgressStore().save(_progress());
      await tester.pumpWidget(_app('/quiz/$demoLectureId'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start over'));
      await tester.pumpAndSettle();
      expect(find.text(demoQuestions.first.stem), findsOneWidget);
      expect(await const QuizProgressStore().load(demoLectureId), isNull);
    });

    testWidgets('an answer is saved and save and exit keeps it', (
      tester,
    ) async {
      await tester.pumpWidget(_app('/'));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.text('home')));
      unawaitedPush(router, '/quiz/$demoLectureId');
      await tester.pumpAndSettle();
      await tester.tap(find.text(demoQuestions.first.choices[2]));
      await tester.pump();
      await tester.tap(find.text('Confirm answer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next question'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save and exit'));
      await tester.pumpAndSettle();
      final saved = await const QuizProgressStore().load(demoLectureId);
      expect(saved?.nextIndex, 1);
      expect(saved?.answers.single.questionId, demoQuestions.first.questionId);
      expect(saved?.answers.single.isCorrect, isTrue);
      expect(find.text('home'), findsOneWidget);
      expect(find.text('Unfinished quizzes'), findsOneWidget);
      expect(find.text('Continue quiz'), findsOneWidget);
    });

    testWidgets('progress from other questions is dropped', (tester) async {
      await const QuizProgressStore().save(_progress(ids: const <int>[9, 8]));
      await tester.pumpWidget(_app('/quiz/$demoLectureId'));
      await tester.pumpAndSettle();
      expect(find.text(demoQuestions.first.stem), findsOneWidget);
      expect(find.text('Picked up where you left off'), findsNothing);
      expect(await const QuizProgressStore().load(demoLectureId), isNull);
    });
  });
}

void unawaitedPush(GoRouter router, String location) {
  router.push<void>(location).ignore();
}
