import 'package:study_coach/core/network/study_coach_api.dart';

/// The signed-in student's profile from `GET /me`: name, daily study time,
/// exam dates and the study streak the server counts from real sessions.
class StudentProfile {
  const new({
    required this.displayName,
    required this.locale,
    required this.dailyMinutes,
    required this.streakDays,
    required this.hasStudiedToday,
    required this.weeklyMinutes,
    required this.examDates,
    this.university = '',
    this.faculty = '',
  });

  factory fromJson(Json json) => StudentProfile(
    displayName: (json['display_name'] as String? ?? '').trim(),
    locale: json['locale'] as String? ?? 'ar',
    dailyMinutes: (json['daily_minutes'] as num?)?.toInt() ?? 60,
    streakDays: (json['streak_days'] as num?)?.toInt() ?? 0,
    hasStudiedToday: json['studied_today'] == true,
    weeklyMinutes: weekFromJson(json['weekly_minutes']),
    examDates: examDatesFromJson(json['exam_dates']),
    university: (json['university'] as String? ?? '').trim(),
    faculty: (json['faculty'] as String? ?? '').trim(),
  );

  /// Whether [json] is a real `/me` answer and not an empty simulated one.
  static bool isProfile(Json json) => json['user_id'] is String;

  final String displayName;
  final String locale;
  final int dailyMinutes;
  final int streakDays;
  final bool hasStudiedToday;

  /// Minutes studied on each of the last 7 days, oldest first, today last.
  final List<int> weeklyMinutes;

  /// Final exam day per course id, as a local date with no time.
  final Map<int, DateTime> examDates;

  /// Free text; empty until the student fills it in (migration 0024).
  final String university;
  final String faculty;
}

/// The streak part of a `/study-sessions` answer.
class StudyStats {
  const new({
    required this.streakDays,
    required this.hasStudiedToday,
    required this.weeklyMinutes,
  });

  factory fromJson(Json json) => StudyStats(
    streakDays: (json['streak_days'] as num?)?.toInt() ?? 0,
    hasStudiedToday: json['studied_today'] == true,
    weeklyMinutes: weekFromJson(json['weekly_minutes']),
  );

  static bool isStats(Json json) => json['streak_days'] is num;

  final int streakDays;
  final bool hasStudiedToday;
  final List<int> weeklyMinutes;
}

/// `[{course_id, exam_on}]` as exam day per course; bad rows are skipped.
Map<int, DateTime> examDatesFromJson(Object? value) {
  final dates = <int, DateTime>{};
  for (final row in value is List ? value : const <Object?>[]) {
    if (row is! Map) {
      continue;
    }
    final courseId = row['course_id'];
    final day = examDayFromJson(row['exam_on']);
    if (courseId is num && day != null) {
      dates[courseId.toInt()] = day;
    }
  }
  return dates;
}

/// Exactly 7 whole numbers; anything missing counts as 0.
List<int> weekFromJson(Object? value) {
  final list = value is List ? value : const <Object?>[];
  return List<int>.generate(7, (i) {
    final entry = i < list.length ? list[i] : null;
    return entry is num ? entry.toInt() : 0;
  });
}

/// Reads `2027-01-15` as a local date, or null when it isn't one.
DateTime? examDayFromJson(Object? value) {
  if (value is! String) {
    return null;
  }
  final parts = value.split('-');
  if (parts.length != 3) {
    return null;
  }
  final numbers = parts.map(int.tryParse).toList();
  if (numbers.contains(null)) {
    return null;
  }
  return DateTime(numbers[0]!, numbers[1]!, numbers[2]!);
}

/// Writes a picked date as the API's `2027-01-15`, ignoring the time.
String examDayToJson(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
