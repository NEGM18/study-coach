import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/today_plan.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/chat/presentation/app_drawer.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const _course = Course(id: 7, code: 'CS301', name: 'Operating systems');

const _items = <PlanItem>[
  PlanItem(
    topicId: 1,
    position: 1,
    action: PlanAction.practice,
    minutes: 25,
    mastery: 0.3,
  ),
  PlanItem(
    topicId: 2,
    position: 2,
    action: PlanAction.review,
    minutes: 10,
    mastery: 0.8,
  ),
];

const _plans = <CoursePlan>[CoursePlan(_course, _items, <int, String>{})];

Widget _drawer(List<CoursePlan> plans) => ProviderScope(
  overrides: [todayPlanProvider.overrideWith((ref, isArabic) async => plans)],
  child: const MaterialApp(
    locale: Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(drawer: AppDrawer(), body: SizedBox()),
  ),
);

Future<ProviderContainer> _openDrawer(
  WidgetTester tester,
  List<CoursePlan> plans,
) async {
  await tester.pumpWidget(_drawer(plans));
  tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(AppDrawer)));
}

void main() {
  group('TodayProgress', () {
    test('counts the minutes of the tasks marked done', () {
      final key = planTaskKeyFor(_course.id, _items.first);
      final progress = TodayProgress.of(_plans, <String>{key});
      expect(progress.totalMinutes, 35);
      expect(progress.doneMinutes, 25);
      expect(progress.minutesLeft, 10);
      expect(progress.isDone, isFalse);
      expect(progress.share, closeTo(25 / 35, 1e-9));
    });

    test('is done once every task is checked', () {
      final keys = <String>{
        for (final item in _items) planTaskKeyFor(_course.id, item),
      };
      final progress = TodayProgress.of(_plans, keys);
      expect(progress.minutesLeft, 0);
      expect(progress.isDone, isTrue);
    });

    test('no plan means nothing to do and nothing done', () {
      final progress = TodayProgress.of(const <CoursePlan>[], const {});
      expect(progress.hasPlan, isFalse);
      expect(progress.isDone, isFalse);
      expect(progress.share, 0);
    });
  });

  group('drawer', () {
    testWidgets("shows the minutes left in today's plan", (tester) async {
      await _openDrawer(tester, _plans);
      expect(find.text('35 min left today'), findsOneWidget);
      expect(find.text('20 min left today'), findsNothing);
    });

    testWidgets('counts down as tasks are checked', (tester) async {
      final container = await _openDrawer(tester, _plans);
      container
          .read(sessionProvider.notifier)
          .toggleTask(planTaskKeyFor(_course.id, _items.first));
      await tester.pumpAndSettle();
      expect(find.text('10 min left today'), findsOneWidget);
      container
          .read(sessionProvider.notifier)
          .toggleTask(planTaskKeyFor(_course.id, _items.last));
      await tester.pumpAndSettle();
      expect(find.text("Today's goal done"), findsOneWidget);
    });

    testWidgets('shows no minutes when there is no plan today', (tester) async {
      await _openDrawer(tester, const <CoursePlan>[]);
      expect(
        find.byKey(const ValueKey<String>('drawer-minutes-left')),
        findsNothing,
      );
    });
  });
}
