import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/data/today_plan.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/notifications/reminder_planner.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The route of the reminder that launched the app; the splash screen
/// opens it after sign-in instead of home.
class PendingReminderRoute extends Notifier<String?> {
  @override
  String? build() => null;

  String? get route => state;

  set route(String? value) => state = value;

  /// Returns the route once and clears it.
  String? take() {
    final route = state;
    state = null;
    return route;
  }
}

final pendingReminderRouteProvider =
    NotifierProvider<PendingReminderRoute, String?>(PendingReminderRoute.new);

/// Sets up the notifications plugin once. A tap on a reminder while the
/// app runs opens its screen.
final reminderInitProvider = FutureProvider<void>((ref) async {
  final scheduler = ref.read(reminderSchedulerProvider);
  final launchRoute = await scheduler.init(
    onOpen: (route) => ref.read(appRouterProvider).go(route),
  );
  if (launchRoute != null) {
    ref.read(pendingReminderRouteProvider.notifier).route = launchRoute;
  }
});

/// Serialises plugin calls and skips them when the reminders are the
/// same as last time.
class ReminderQueue {
  new(this._scheduler);

  final ReminderScheduler _scheduler;
  Future<void> _last = Future<void>.value();
  String? _signature;

  void replaceAll(List<PlannedReminder> reminders, AppLocalizations l10n) {
    final signature = reminders.map((r) => r.signature).join('\n');
    if (signature == _signature) {
      return;
    }
    _signature = signature;
    _last = _last.then(
      (_) => _scheduler.replaceAll(
        reminders,
        channelName: l10n.reminderChannelName,
        channelDescription: l10n.reminderChannelDescription,
      ),
    );
  }

  /// Completes when every queued plugin call has finished.
  Future<void> get idle => _last;
}

final reminderQueueProvider = Provider<ReminderQueue>(
  (ref) => ReminderQueue(ref.watch(reminderSchedulerProvider)),
);

/// Clock for reminder times; tests override it.
final reminderClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Keeps the phone's reminders in step with the settings, the exam dates
/// and today's plan. Watched once by the app root.
final reminderSyncProvider = Provider<void>((ref) {
  if (!ref.watch(reminderInitProvider).hasValue) {
    return;
  }
  final settings = ref.watch(reminderSettingsProvider).value;
  if (settings == null) {
    return;
  }
  final locale = ref.watch(localeProvider);
  final isArabic = locale.languageCode == 'ar';
  final session = ref.watch(sessionProvider);
  final wantsPlan = settings.isAllowed && settings.isDailyOn;
  final wantsExams =
      settings.isAllowed && settings.isExamOn && session.examDates.isNotEmpty;

  final plan = wantsPlan ? ref.watch(todayPlanProvider(isArabic)) : null;
  final courses = wantsExams ? ref.watch(coursesProvider) : null;
  if ((plan?.isLoading ?? false) || (courses?.isLoading ?? false)) {
    return;
  }

  final l10n = lookupAppLocalizations(locale);
  final reminders = planReminders(
    now: ref.watch(reminderClockProvider)(),
    settings: settings,
    l10n: l10n,
    plan: summarizePlan(plan?.value, session.doneTaskKeys),
    exams: examDatesFor(session, courses?.value, isArabic: isArabic),
  );
  ref.read(reminderQueueProvider).replaceAll(reminders, l10n);
});

/// Today's minutes, first topic and done state, from the plan screen's
/// plan; an unknown plan gives the generic reminder text.
PlanSummary summarizePlan(List<CoursePlan>? plans, Set<String> doneKeys) {
  if (plans == null || plans.isEmpty) {
    return const PlanSummary(minutes: 0, firstTopic: null, isDone: false);
  }
  final first = plans.first;
  final rows = <(int, PlanItem)>[
    for (final plan in plans)
      for (final item in plan.items) (plan.course.id, item),
  ];
  final minutes = rows.fold<int>(0, (sum, row) => sum + row.$2.minutes);
  final isDone = rows.every(
    (row) => doneKeys.contains(planTaskKey(row.$1, row.$2)),
  );
  return PlanSummary(
    minutes: minutes,
    firstTopic: first.topicNames[first.items.first.topicId],
    isDone: isDone,
  );
}

/// Exam dates of the student's selected courses, with course names.
List<ExamDate> examDatesFor(
  SessionState session,
  List<Course>? courses, {
  required bool isArabic,
}) {
  final byId = <int, Course>{
    for (final course in courses ?? const <Course>[]) course.id: course,
  };
  return <ExamDate>[
    for (final MapEntry(key: courseId, value: date)
        in session.examDates.entries)
      if (session.selectedCourseIds.contains(courseId) &&
          byId[courseId] != null)
        ExamDate(
          courseName: byId[courseId]!.displayName(isArabic: isArabic),
          date: date,
        ),
  ];
}

/// Formats a reminder time for the screen in the app's language.
String formatReminderTime(BuildContext context, ReminderSettings settings) =>
    MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay(hour: settings.hour, minute: settings.minute));
