import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// One reminder to put on the phone.
class PlannedReminder {
  const new({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.route,
  });

  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// Where a tap on the reminder opens the app.
  final String route;

  /// Stable text form, used to skip rescheduling when nothing changed.
  String get signature => '$id|${at.toIso8601String()}|$title|$body|$route';
}

/// Today's study plan as the reminder describes it.
class PlanSummary {
  const new({
    required this.minutes,
    required this.firstTopic,
    required this.isDone,
  });

  /// Planned minutes for today; 0 when the plan is empty or unknown.
  final int minutes;

  /// Name of the first task's topic, or null when unknown.
  final String? firstTopic;

  /// Every task of today's plan is checked off.
  final bool isDone;
}

/// One exam the student set a date for.
class ExamDate {
  const new({required this.courseName, required this.date});

  final String courseName;
  final DateTime date;
}

/// Days ahead that get a daily reminder. Rescheduled every time the app
/// opens or the plan changes, so the window keeps moving.
const int dailyReminderDays = 7;

/// Days before an exam that get a reminder.
const List<int> examReminderDaysBefore = <int>[3, 1];

const int _dailyIdBase = 1000;
const int _examIdBase = 2000;

/// Works out every reminder to schedule from [now] on. Pure, so it is
/// tested without the notifications plugin.
List<PlannedReminder> planReminders({
  required DateTime now,
  required ReminderSettings settings,
  required AppLocalizations l10n,
  required PlanSummary plan,
  required List<ExamDate> exams,
}) {
  if (!settings.isAllowed) {
    return const <PlannedReminder>[];
  }
  return <PlannedReminder>[
    if (settings.isDailyOn) ..._daily(now, settings, l10n, plan),
    if (settings.isExamOn) ..._exams(now, settings, l10n, exams),
  ];
}

List<PlannedReminder> _daily(
  DateTime now,
  ReminderSettings settings,
  AppLocalizations l10n,
  PlanSummary plan,
) {
  final topic = plan.firstTopic;
  final body = plan.minutes > 0 && topic != null
      ? l10n.reminderDailyBody(plan.minutes, topic)
      : l10n.reminderDailyBodyGeneric;
  final reminders = <PlannedReminder>[];
  for (var day = 0; day < dailyReminderDays; day++) {
    final at = DateTime(
      now.year,
      now.month,
      now.day + day,
      settings.hour,
      settings.minute,
    );
    if (!at.isAfter(now) || (day == 0 && plan.isDone)) {
      continue;
    }
    reminders.add(
      PlannedReminder(
        id: _dailyIdBase + day,
        at: at,
        title: l10n.reminderDailyTitle,
        body: body,
        route: '/plan',
      ),
    );
  }
  return reminders;
}

List<PlannedReminder> _exams(
  DateTime now,
  ReminderSettings settings,
  AppLocalizations l10n,
  List<ExamDate> exams,
) {
  final sorted = [...exams]..sort((a, b) => a.date.compareTo(b.date));
  final reminders = <PlannedReminder>[];
  for (final (index, exam) in sorted.indexed) {
    for (final daysBefore in examReminderDaysBefore) {
      final at = DateTime(
        exam.date.year,
        exam.date.month,
        exam.date.day - daysBefore,
        settings.hour,
        settings.minute,
      );
      if (!at.isAfter(now)) {
        continue;
      }
      reminders.add(
        PlannedReminder(
          id: _examIdBase + index * 10 + daysBefore,
          at: at,
          title: l10n.reminderExamTitle(exam.courseName),
          body: l10n.reminderExamBody(daysBefore),
          route: '/progress',
        ),
      );
    }
  }
  return reminders;
}
