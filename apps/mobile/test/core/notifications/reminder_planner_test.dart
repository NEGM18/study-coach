import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/notifications/reminder_planner.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));
  final on = ReminderSettings.defaults.copyWith(
    isDailyOn: true,
    isAllowed: true,
  );
  const plan = PlanSummary(
    minutes: 45,
    firstTopic: 'CPU Scheduling',
    isDone: false,
  );

  List<PlannedReminder> run({
    required DateTime now,
    ReminderSettings? settings,
    PlanSummary summary = plan,
    List<ExamDate> exams = const <ExamDate>[],
    AppLocalizations? l10n,
  }) => planReminders(
    now: now,
    settings: settings ?? on,
    l10n: l10n ?? en,
    plan: summary,
    exams: exams,
  );

  test('one daily reminder at the study time for each of the next 7 days', () {
    final reminders = run(now: DateTime(2026, 12, 23, 10));

    expect(reminders, hasLength(dailyReminderDays));
    expect(reminders.first.at, DateTime(2026, 12, 23, 20));
    expect(reminders.last.at, DateTime(2026, 12, 29, 20));
    expect(reminders.map((r) => r.id).toSet(), hasLength(7));
    expect(reminders.first.title, 'Time to study');
    expect(reminders.first.body, '45 min today, starting with CPU Scheduling.');
    expect(reminders.first.route, '/plan');
  });

  test('skips today once the time has passed or the plan is done', () {
    final late = run(now: DateTime(2026, 12, 23, 21));
    expect(late.first.at, DateTime(2026, 12, 24, 20));
    expect(late, hasLength(dailyReminderDays - 1));

    final done = run(
      now: DateTime(2026, 12, 23, 10),
      summary: const PlanSummary(minutes: 45, firstTopic: 'X', isDone: true),
    );
    expect(done.first.at, DateTime(2026, 12, 24, 20));
  });

  test('uses the chosen time and crosses month ends', () {
    final reminders = run(
      now: DateTime(2026, 12, 30, 6),
      settings: on.copyWith(hour: 7, minute: 30),
    );
    expect(reminders.first.at, DateTime(2026, 12, 30, 7, 30));
    expect(reminders[2].at, DateTime(2027, 1, 1, 7, 30));
  });

  test('unknown plan gives the generic text', () {
    final reminders = run(
      now: DateTime(2026, 12, 23, 10),
      summary: const PlanSummary(minutes: 0, firstTopic: null, isDone: false),
    );
    expect(reminders.first.body, 'Your study plan for today is ready.');
  });

  test('nothing is scheduled until the phone allows notifications', () {
    final reminders = run(
      now: DateTime(2026, 12, 23, 10),
      settings: on.copyWith(isAllowed: false),
      exams: <ExamDate>[
        ExamDate(courseName: 'OS', date: DateTime(2026, 12, 30)),
      ],
    );
    expect(reminders, isEmpty);
  });

  test('daily off keeps only the exam reminders, 3 days and 1 day before', () {
    final reminders = run(
      now: DateTime(2026, 12, 23, 10),
      settings: on.copyWith(isDailyOn: false),
      exams: <ExamDate>[
        ExamDate(courseName: 'Operating Systems', date: DateTime(2026, 12, 30)),
      ],
    );
    expect(reminders.map((r) => r.at), <DateTime>[
      DateTime(2026, 12, 27, 20),
      DateTime(2026, 12, 29, 20),
    ]);
    expect(reminders.first.title, 'Operating Systems exam soon');
    expect(
      reminders.first.body,
      'Your exam is in 3 days. A short quiz now helps.',
    );
    expect(
      reminders.last.body,
      'Your exam is tomorrow. A short quiz now helps.',
    );
    expect(reminders.first.route, '/progress');
  });

  test('exam reminders in the past are dropped and ids never clash', () {
    final reminders = run(
      now: DateTime(2026, 12, 28, 10),
      exams: <ExamDate>[
        ExamDate(courseName: 'A', date: DateTime(2026, 12, 30)),
        ExamDate(courseName: 'B', date: DateTime(2027, 1, 10)),
      ],
    );
    final exam = reminders.where((r) => r.route == '/progress').toList();
    expect(exam.map((r) => r.at), <DateTime>[
      DateTime(2026, 12, 29, 20),
      DateTime(2027, 1, 7, 20),
      DateTime(2027, 1, 9, 20),
    ]);
    final ids = reminders.map((r) => r.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('writes the reminders in Arabic', () {
    final reminders = run(
      now: DateTime(2026, 12, 23, 10),
      l10n: ar,
      exams: <ExamDate>[
        ExamDate(courseName: 'نظم التشغيل', date: DateTime(2026, 12, 25)),
      ],
    );
    expect(reminders.first.title, 'وقت المذاكرة');
    expect(reminders.first.body, '45 دقيقة النهارده، هنبدأ بـ CPU Scheduling.');
    final exam = reminders.firstWhere((r) => r.route == '/progress');
    expect(exam.title, 'امتحان نظم التشغيل قرّب');
    expect(exam.body, 'امتحانك بكرة. كويز صغير دلوقتي هيفرق.');
  });
}
