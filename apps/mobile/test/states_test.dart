import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/courses/data/courses.dart';
import 'package:study_coach/features/courses/presentation/library_screen.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'support/fake.dart';
import 'support/flow.dart';

void main() {
  test(
    'mocked course and summary providers map snake case and pending',
    () async {
      final fake = Fixture()..problems['/lectures/5/summary'] = 404;
      final container = ProviderContainer.test(
        overrides: [apiClientProvider.overrideWithValue(fake.api)],
      );
      expect((await container.read(coursesProvider.future)).first.courseId, 1);
      expect(await container.read(summaryProvider(5).future), isNull);
    },
  );

  for (final ar in [true, false]) {
    Future<AppLocalizations> open(WidgetTester tester, Fixture fake) async {
      await tester.pumpWidget(fake.app(signedIn: true));
      await tester.pumpAndSettle();
      if (!ar) await tap(tester, find.byType(LanguageButton));
      final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
      await tap(tester, find.byType(CourseCover));
      return t;
    }

    testWidgets('empty study plan and null readiness $ar', (tester) async {
      final fake = Fixture();
      final t = await open(tester, fake);
      await tap(tester, find.text(t.plan));
      expect(find.text(t.emptyPlan), findsOneWidget);
      expect(fake.calls.where((r) => r.path == '/study-plan'), hasLength(1));
      await tester.drag(find.text(t.emptyPlan), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(fake.calls.where((r) => r.path == '/study-plan'), hasLength(2));
      await tap(tester, find.text(t.progress));
      expect(find.text(t.unrated), findsOneWidget);
      await tap(tester, find.text(t.scope));
      await tap(tester, find.text('Queues').last);
      await tap(tester, find.text(t.apply));
      expect(fake.calls.last.uri.queryParametersAll['topic_ids'], ['2', '3']);
    });
    testWidgets('pending and failed lecture $ar', (tester) async {
      final fake = Fixture()..uploaded = true;
      fake.states
        ..clear()
        ..addAll(['pending', 'pending', 'pending', 'failed']);
      final t = await open(tester, fake);
      await tap(tester, find.text('Queues'), settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text(t.pending), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text(t.jobFailed), findsOneWidget);
    });
    testWidgets('missing summary, empty questions and retryable errors $ar', (
      tester,
    ) async {
      final fake = Fixture()
        ..uploaded = true
        ..problems['/lectures/5/summary'] = 404
        ..empty.add('/lectures/5/questions');
      final t = await open(tester, fake);
      await tap(tester, find.text('Queues'));
      expect(find.byType(LectureContent), findsOneWidget);
      expect(find.text(t.pendingSummary), findsOneWidget);
      fake.problems['/lectures/5/summary'] = 500;
      await tap(tester, find.text(t.retry));
      expect(find.text(t.failed), findsWidgets);
      await tap(tester, find.byKey(const Key('open-quiz')));
      expect(find.text(t.emptyQuiz), findsOneWidget);
    });
    testWidgets('loading courses $ar', (tester) async {
      final fake = Fixture()..holdStatus = 600;
      await tester.pumpWidget(fake.app(signedIn: true));
      await tester.pump();
      if (!ar) {
        await tester.tap(find.byType(LanguageButton));
        await tester.pump();
      }
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(CourseCover), findsWidgets);
      // The course library next resolves the plan, then the most recent lecture.
      await tester.pumpAndSettle();
      final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
      expect(find.text(t.addFirst), findsOneWidget);
    });
    testWidgets('file type feedback $ar', (tester) async {
      final fake = Fixture()..file = 'bad.exe';
      final t = await open(tester, fake);
      await tap(tester, find.byKey(const Key('open-upload')));
      await tap(tester, find.byKey(const Key('choose-file')));
      expect(find.text(t.unsupported), findsOneWidget);
      expect(fake.uploaded, isFalse);
    });
  }
}
