// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
import 'package:study_coach/core/demo/demo_data.dart';

/// The server's week rules (supabase/functions/api/plan_week.ts), copied so
/// the demo plan spreads over days and says why it changed, like the real one.
const int demoWeekLength = 7;
const int demoFollowUpGapDays = 2;
const int demoFollowUpMinutes = 5;

String demoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

DateTime _date(DateTime at) => DateTime.utc(at.year, at.month, at.day);

/// Spreads [plans] (course id → plan items in order) over the week.
List<Json> demoBuildWeek({
  required Map<int, List<Json>> plans,
  required Map<int, DateTime> examDates,
  required DateTime today,
  required int dailyMinutes,
}) {
  final start = _date(today);
  final days = <Json>[
    for (var i = 0; i < demoWeekLength; i++)
      <String, Object?>{
        'date': demoDay(start.add(Duration(days: i))),
        'minutes': 0,
        'tasks': <Json>[],
        'exams': <int>[
          for (final MapEntry(:key, :value) in examDates.entries)
            if (_date(value).difference(start).inDays == i) key,
        ],
      },
  ];
  final load = List<int>.filled(demoWeekLength, 0);
  int deadline(int courseId) {
    final exam = examDates[courseId];
    if (exam == null) {
      return demoWeekLength - 1;
    }
    final untilExam = _date(exam).difference(start).inDays;
    if (untilExam < 0) {
      return -1;
    }
    return (untilExam - 1).clamp(0, demoWeekLength - 1);
  }

  int place(int minutes, int from, int last) {
    for (var day = from; day <= last; day++) {
      if (load[day] + minutes <= dailyMinutes) {
        return day;
      }
    }
    var best = from;
    for (var day = from; day <= last; day++) {
      if (load[day] < load[best]) {
        best = day;
      }
    }
    return best;
  }

  void add(int day, Json task) {
    (days[day]['tasks']! as List<Json>).add(task);
    load[day] += task['minutes']! as int;
    days[day]['minutes'] = load[day];
  }

  final pending =
      <(int, Json, int)>[
        for (final MapEntry(:key, :value) in plans.entries)
          for (final item in value)
            if (deadline(key) >= 0) (key, item, deadline(key)),
      ]..sort((a, b) {
        final byDeadline = a.$3.compareTo(b.$3);
        if (byDeadline != 0) {
          return byDeadline;
        }
        final byPosition = (a.$2['position']! as int).compareTo(
          b.$2['position']! as int,
        );
        return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
      });
  final followUps = <(int, int, Json)>[];
  for (final (courseId, item, last) in pending) {
    final task = <String, Object?>{
      'course_id': courseId,
      'topic_id': item['topic_id'],
      'action': item['action'],
      'minutes': item['minutes'],
      'mastery': item['mastery'],
      'is_follow_up': false,
    };
    final day = place(task['minutes']! as int, 0, last);
    add(day, task);
    if (item['action'] == 'practice' && day + demoFollowUpGapDays <= last) {
      followUps.add((
        day + demoFollowUpGapDays,
        last,
        <String, Object?>{
          ...task,
          'action': 'review',
          'minutes': demoFollowUpMinutes,
          'is_follow_up': true,
        },
      ));
    }
  }
  for (final (from, last, task) in followUps) {
    add(place(task['minutes']! as int, from, last), task);
  }
  return days;
}

String _key(Json task) =>
    '${task['course_id']}:${task['topic_id']}:${task['is_follow_up'] == true ? 'f' : 'm'}';

Map<String, (String, Json)> _index(List<Json> days, String from) {
  final out = <String, (String, Json)>{};
  for (final day in days) {
    final date = day['date']! as String;
    if (date.compareTo(from) < 0) {
      continue;
    }
    for (final task in day['tasks']! as List<Json>) {
      out.putIfAbsent(_key(task), () => (date, task));
    }
  }
  return out;
}

/// What changed between two weeks, from [today] on (plan_week.ts diffWeeks).
List<Json> demoDiffWeeks(List<Json> before, List<Json> after, String today) {
  final oldLast = before.isEmpty ? today : before.last['date']! as String;
  final old = _index(before, today);
  final now = _index(after, today);
  Json item(
    String kind,
    Json task,
    String? fromDate,
    String? toDate,
    Json? was,
  ) => <String, Object?>{
    'kind': kind,
    'course_id': task['course_id'],
    'topic_id': task['topic_id'],
    'is_follow_up': task['is_follow_up'],
    'from_date': fromDate,
    'to_date': toDate,
    'from_action': was?['action'],
    'to_action': kind == 'removed' ? null : task['action'],
    'from_minutes': was?['minutes'],
    'to_minutes': kind == 'removed' ? null : task['minutes'],
  };
  final items = <Json>[];
  for (final MapEntry(:key, value: (date, task)) in now.entries) {
    final was = old[key];
    if (was == null) {
      if (date.compareTo(oldLast) <= 0) {
        items.add(item('added', task, null, date, null));
      }
    } else if (was.$1 != date ||
        was.$2['minutes'] != task['minutes'] ||
        was.$2['action'] != task['action']) {
      items.add(item('changed', task, was.$1, date, was.$2));
    }
  }
  for (final MapEntry(:key, value: (date, task)) in old.entries) {
    if (!now.containsKey(key)) {
      items.add(item('removed', task, date, null, task));
    }
  }
  return items;
}
