import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/features/lectures/presentation/upload_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'support/fake.dart';
import 'support/flow.dart';

void main() {
  for (final ar in [true, false]) {
    final action = find.byKey(const Key('next-action'));
    Future<AppLocalizations> arrive(WidgetTester tester, Fixture fake) async {
      addTearDown(fake.api.close);
      await tester.pumpWidget(fake.app(signedIn: true));
      await tester.pumpAndSettle();
      if (!ar) await tap(tester, find.byType(LanguageButton));
      await tester.pumpAndSettle();
      final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
      expect(find.text(t.helloName('Amr')), findsOneWidget);
      return t;
    }

    testWidgets(
      'Home opens a timed task with the plan topic and duration, Arabic = $ar',
      (tester) async {
        final fake = Fixture()..previousSession = true;
        final t = await arrive(tester, fake);
        expect(find.text(t.startFocus), findsOneWidget);
        await tap(tester, action);
        expect(find.text('10:00'), findsOneWidget);
        expect(find.text(t.focusReview), findsOneWidget);
        await tap(tester, find.text(t.focusClose));
        expect(fake.calls.every((req) => req.method == 'GET'), isTrue);
      },
    );
    testWidgets('A new student can upload directly from Home, Arabic = $ar', (
      tester,
    ) async {
      final fake = Fixture();
      final t = await arrive(tester, fake);
      expect(find.text(t.addFirst), findsOneWidget);
      await tap(tester, action);
      expect(find.byType(UploadScreen), findsOneWidget);
      expect(find.byKey(const Key('choose-file')), findsOneWidget);
    });
    testWidgets(
      'Resume the latest ready lecture when no plan exists, Arabic = $ar',
      (tester) async {
        final fake = Fixture()..uploaded = true;
        final t = await arrive(tester, fake);
        expect(find.text(t.openLesson), findsOneWidget);
        await tap(tester, action);
        expect(find.byType(LectureScreen), findsOneWidget);
        expect(find.textContaining('Queues follow'), findsOneWidget);
      },
    );
    testWidgets(
      'An older API still permits an upload without showing false history, Arabic = $ar',
      (tester) async {
        final fake = Fixture()..problems['/lectures'] = 405;
        final t = await arrive(tester, fake);
        expect(find.text(t.openCourse), findsOneWidget);
        await tap(tester, action);
        expect(find.text(t.availableLater), findsOneWidget);
        await tap(tester, find.byKey(const Key('open-upload')));
        expect(find.byType(UploadScreen), findsOneWidget);
      },
    );
  }
}
