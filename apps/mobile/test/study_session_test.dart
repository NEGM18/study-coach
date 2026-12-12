import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/readiness/presentation/progress_screen.dart';
import 'package:study_coach/features/study_plan/presentation/plan_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'support/fake.dart';
import 'support/flow.dart' show tap;

const _topics = [
  Topic(topicId: 1, name: 'Queues', description: ''),
  Topic(topicId: 2, name: 'Stacks', description: ''),
  Topic(topicId: 3, name: 'Linked lists', description: ''),
];

void main() {
  for (final lang in ['ar', 'en']) {
    for (final size in [
      const Size(390, 844),
      const Size(320, 640),
      const Size(812, 375),
    ]) {
      testWidgets('$lang plan, study timer and readiness at $size', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        final large = size.width != 390;
        final platform = tester.platformDispatcher
          ..textScaleFactorTestValue = large ? 2 : 1
          ..accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
            disableAnimations: large,
          );
        addTearDown(tester.view.reset);
        addTearDown(platform.clearAllTestValues);
        final fake = Fixture();
        addTearDown(fake.api.close);
        Future<void> show(Widget page) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [apiClientProvider.overrideWithValue(fake.api)],
              child: MaterialApp(
                theme: large ? AppTheme.dark : AppTheme.light,
                locale: Locale(lang),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(body: page),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await show(const PlanScreen(1, _topics, afterQuiz: false));
        final t = AppLocalizations.of(tester.element(find.byType(PlanScreen)));
        expect(find.text(t.emptyPlan), findsOneWidget);
        expect(find.text(t.focusStart), findsNothing);
        fake.previousSession = true;
        await tap(tester, find.byTooltip(t.refresh));
        expect(find.text('30'), findsOneWidget);
        expect(find.text(t.review), findsOneWidget);
        await tap(tester, find.text(t.focusStart));
        expect(find.text(t.focusReview), findsOneWidget);
        expect(find.text('10:00'), findsOneWidget);
        await tap(tester, find.text(t.focusPause));
        final countdown = find.textContaining(RegExp(r'^\d+:\d\d$'));
        final paused = tester.widget<Text>(countdown).data;
        await tester.pump(const Duration(seconds: 3));
        expect(find.text(paused!), findsOneWidget);
        await tap(tester, find.text(t.focusContinue));
        expect(find.text(t.focusPause), findsOneWidget);
        await tap(tester, find.text(t.focusReset));
        expect(find.text('10:00'), findsOneWidget);
        await tap(tester, find.text(t.focusClose));
        expect(find.text(t.focusPause), findsNothing);
        await tap(tester, find.text(t.practice));
        expect(find.text(t.focusPractice), findsOneWidget);
        await tap(tester, find.text(t.focusClose));
        await tap(tester, find.text(t.assess));
        expect(find.text(t.focusAssess), findsOneWidget);
        await tap(tester, find.text(t.focusClose));
        expect(fake.calls.every((e) => e.method == 'GET'), isTrue);
        await show(const ProgressScreen(1, _topics));
        expect(find.text('67%'), findsWidgets);
        expect(find.text('33%'), findsOneWidget);
        expect(find.text('1 / 3'), findsOneWidget);
      });
    }
  }
}
