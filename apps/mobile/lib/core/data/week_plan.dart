import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';

/// The study plan as days (`GET /study-plan/week`): every course's plan
/// spread over the next 7 days up to its exam, and the latest change to it
/// with the reason the server recorded.

int _int(Object? value) => value is num ? value.toInt() : 0;

int? _intOrNull(Object? value) => value is num ? value.toInt() : null;

String? _string(Object? value) => value is String ? value : null;

PlanAction? _action(Object? value) {
  for (final action in PlanAction.values) {
    if (action.name == value) {
      return action;
    }
  }
  return null;
}

List<Json> _rows(Object? value) => <Json>[
  for (final row in value is List ? value : const <Object?>[])
    if (row is Map) Map<String, Object?>.from(row),
];

/// One task on one day.
class WeekTask {
  const new({
    required this.courseId,
    required this.topicId,
    required this.action,
    required this.minutes,
    this.mastery,
    this.isFollowUp = false,
  });

  factory fromJson(Json json) => WeekTask(
    courseId: _int(json['course_id']),
    topicId: _int(json['topic_id']),
    action: _action(json['action']) ?? PlanAction.practice,
    minutes: _int(json['minutes']),
    mastery: (json['mastery'] as num?)?.toDouble(),
    isFollowUp: json['is_follow_up'] == true,
  );

  final int courseId;
  final int topicId;
  final PlanAction action;
  final int minutes;
  final double? mastery;

  /// A short review two days after a practice task (spaced practice).
  final bool isFollowUp;

  /// The same task as a plan item, for the checkable task tiles.
  PlanItem toPlanItem(int position) => PlanItem(
    topicId: topicId,
    position: position,
    action: action,
    minutes: minutes,
    mastery: mastery,
  );
}

/// One day of the week plan.
class PlanDay {
  const new({
    required this.date,
    required this.minutes,
    required this.tasks,
    this.examCourseIds = const <int>[],
  });

  factory fromJson(Json json) => PlanDay(
    date: _string(json['date']) ?? '',
    minutes: _int(json['minutes']),
    tasks: _rows(json['tasks']).map(WeekTask.fromJson).toList(),
    examCourseIds: <int>[
      for (final id in json['exams'] is List ? json['exams']! as List : [])
        ?_intOrNull(id),
    ],
  );

  /// The student's local day, YYYY-MM-DD.
  final String date;
  final int minutes;
  final List<WeekTask> tasks;

  /// Courses whose exam is on this day.
  final List<int> examCourseIds;

  DateTime get day => DateTime.parse(date);
}

/// One thing that moved, was added, dropped or changed size.
class PlanChangeItem {
  const new({
    required this.kind,
    required this.courseId,
    required this.topicId,
    this.isFollowUp = false,
    this.fromDate,
    this.toDate,
    this.fromAction,
    this.toAction,
    this.fromMinutes,
    this.toMinutes,
  });

  factory fromJson(Json json) => PlanChangeItem(
    kind: _string(json['kind']) ?? 'changed',
    courseId: _int(json['course_id']),
    topicId: _int(json['topic_id']),
    isFollowUp: json['is_follow_up'] == true,
    fromDate: _string(json['from_date']),
    toDate: _string(json['to_date']),
    fromAction: _action(json['from_action']),
    toAction: _action(json['to_action']),
    fromMinutes: _intOrNull(json['from_minutes']),
    toMinutes: _intOrNull(json['to_minutes']),
  );

  /// `added`, `removed` or `changed`.
  final String kind;
  final int courseId;
  final int topicId;
  final bool isFollowUp;
  final String? fromDate;
  final String? toDate;
  final PlanAction? fromAction;
  final PlanAction? toAction;
  final int? fromMinutes;
  final int? toMinutes;

  /// Minutes this item adds to the plan (negative when it takes some off).
  int get minutesDelta => (toMinutes ?? 0) - (fromMinutes ?? 0);

  bool get isMove =>
      kind == 'changed' &&
      fromDate != null &&
      toDate != null &&
      fromDate != toDate;
}

/// A quiz result the plan changed after.
class PlanQuizResult {
  const new({
    required this.courseId,
    required this.topicId,
    required this.correct,
    required this.total,
  });

  factory fromJson(Json json) => PlanQuizResult(
    courseId: _int(json['course_id']),
    topicId: _int(json['topic_id']),
    correct: _int(json['correct']),
    total: _int(json['total']),
  );

  final int courseId;
  final int topicId;
  final int correct;
  final int total;
}

/// The latest change to the plan, and what the student did that caused it.
class PlanChange {
  const new({
    required this.id,
    required this.createdAt,
    required this.items,
    this.quizResults = const <PlanQuizResult>[],
    this.examChanges = const <(int, String?)>[],
    this.dailyMinutesTo,
  });

  factory fromJson(Json json) {
    final reason = json['reason'] is Map
        ? Map<String, Object?>.from(json['reason']! as Map)
        : const <String, Object?>{};
    final minutes = reason['daily_minutes'];
    return PlanChange(
      id: _int(json['change_id']),
      createdAt:
          DateTime.tryParse(_string(json['created_at']) ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      items: _rows(json['items']).map(PlanChangeItem.fromJson).toList(),
      quizResults: _rows(reason['quiz_results'])
          .map(PlanQuizResult.fromJson)
          .toList(),
      examChanges: <(int, String?)>[
        for (final row in _rows(reason['exam_changes']))
          (_int(row['course_id']), _string(row['exam_on'])),
      ],
      dailyMinutesTo: minutes is Map ? _intOrNull(minutes['to']) : null,
    );
  }

  final int id;
  final DateTime createdAt;
  final List<PlanChangeItem> items;

  /// Weakest result first.
  final List<PlanQuizResult> quizResults;

  /// (course id, new exam date or null when removed).
  final List<(int, String?)> examChanges;
  final int? dailyMinutesTo;
}

class WeekPlan {
  const new({
    required this.today,
    required this.dailyMinutes,
    required this.days,
    this.change,
  });

  factory fromJson(Json json) => WeekPlan(
    today: _string(json['today']) ?? '',
    dailyMinutes: _int(json['daily_minutes']),
    days: _rows(json['days']).map(PlanDay.fromJson).toList(),
    change: json['change'] is Map
        ? PlanChange.fromJson(Map<String, Object?>.from(json['change']! as Map))
        : null,
  );

  final String today;
  final int dailyMinutes;
  final List<PlanDay> days;
  final PlanChange? change;
}

/// The week plan. The quiz screen refreshes it once a quiz is finished (not
/// after each answer), so the change it records names the whole quiz.
final FutureProvider<WeekPlan> weekPlanProvider = FutureProvider<WeekPlan>((
  ref,
) async {
  final (courseIds, examDates, dailyMinutes) = ref.watch(
    sessionProvider.select(
      (state) => (state.selectedCourseIds, state.examDates, state.dailyMinutes),
    ),
  );
  final row = await ref
      .watch(studyCoachApiProvider)
      .getWeekPlan(
        courseIds: courseIds.toList()..sort(),
        examDates: examDates,
        dailyMinutes: dailyMinutes,
      );
  return WeekPlan.fromJson(row);
});
