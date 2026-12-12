import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/courses/presentation/library_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'support/fake.dart';
import 'support/flow.dart';

void main() {
  for (final ar in [true, false]) {
    testWidgets('Registration validates before calling auth $ar', (
      tester,
    ) async {
      final fixture = Fixture();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      if (!ar) await tap(tester, find.byType(LanguageButton));
      final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
      await tap(tester, find.text(t.signup));
      await tap(tester, find.byKey(const Key('submit-auth')));
      expect(find.text(t.missingName), findsOneWidget);
      expect(find.text(t.badEmail), findsOneWidget);
      await tester.enterText(find.byKey(const Key('email')), 'invalid');
      await tester.enterText(find.byKey(const Key('password')), 'weak');
      await tap(tester, find.byKey(const Key('submit-auth')));
      expect(find.text(t.badEmail), findsOneWidget);
      expect(find.text(t.badPassword), findsOneWidget);
      expect(fixture.session.userId, isNull);
      await tester.enterText(find.byKey(const Key('name')), 'Student');
      await tester.enterText(
        find.byKey(const Key('email')),
        'test@example.invalid',
      );
      await tester.enterText(find.byKey(const Key('password')), 'test-only');
      fixture.session.problem = AuthProblem.taken;
      await tap(tester, find.byKey(const Key('submit-auth')));
      expect(find.text(t.taken), findsOneWidget);
      fixture.session.problem = null;
      await tap(tester, find.byKey(const Key('submit-auth')));
      expect(find.text(t.courses), findsOneWidget);
      await fixture.session.signOut();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('submit-auth')), findsOneWidget);
    });

    testWidgets('Auth failures and course recovery in Arabic = $ar', (
      tester,
    ) async {
      final fixture = Fixture();
      addTearDown(fixture.api.close);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      if (!ar) await tap(tester, find.byType(LanguageButton));
      final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
      final submit = find.byKey(const Key('submit-auth'));
      await tap(tester, submit);
      expect(find.text(t.badEmail), findsOneWidget);
      expect(find.text(t.missingPassword), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('email')),
        'test@example.invalid',
      );
      await tester.enterText(find.byKey(const Key('password')), 'test-only');
      for (final (error, message) in [
        (AuthProblem.invalid, t.incorrect),
        (AuthProblem.offline, t.offline),
        (AuthProblem.unconfirmed, t.verify),
      ]) {
        fixture.session.problem = error;
        await tap(tester, submit);
        expect(find.text(message), findsOneWidget);
        expect(fixture.calls, isEmpty);
      }
      fixture.session.problem = null;
      fixture.problems['/courses'] = 500;
      await tap(tester, submit);
      expect(find.text(t.failed), findsOneWidget);
      fixture.problems.clear();
      fixture.empty.add('/courses');
      await tap(tester, find.text(t.retry));
      expect(find.text(t.noCourses), findsOneWidget);
      await tap(tester, find.byTooltip(t.account));
      await tap(tester, find.text(t.signout));
      expect(submit, findsOneWidget);
    });

    for (final size in [const Size(320, 640), const Size(812, 375)]) {
      testWidgets('Dark mode, large text and reduced motion $ar $size', (
        tester,
      ) async {
        final platform = tester.platformDispatcher
          ..platformBrightnessTestValue = Brightness.dark
          ..textScaleFactorTestValue = 2
          ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
            disableAnimations: true,
          );
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        addTearDown(platform.clearAllTestValues);
        final fixture = Fixture();
        await tester.pumpWidget(fixture.app(signedIn: true));
        await tester.pumpAndSettle();
        if (!ar) await tap(tester, find.byType(LanguageButton));
        final t = AppLocalizations.of(tester.element(find.byType(Wordmark)));
        await tap(tester, find.byType(CourseCover));
        await tap(tester, find.text(t.progress));
        expect(find.text(t.unrated), findsOneWidget);
        await tap(tester, find.text(t.plan));
        expect(find.text(t.emptyPlan), findsOneWidget);
      });
    }
  }
}
