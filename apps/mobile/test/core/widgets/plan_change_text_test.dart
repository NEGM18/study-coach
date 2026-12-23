import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/week_plan.dart';
import 'package:study_coach/core/widgets/plan_change_text.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const Map<int, String> _topics = <int, String>{2: 'Deadlocks', 3: 'Trees'};

String? _text(Map<String, Object?> json, {String locale = 'en'}) =>
    planChangeText(
      PlanChange.fromJson(json),
      l10n: lookupAppLocalizations(Locale(locale)),
      today: '2026-12-23',
      locale: locale,
      topicName: (id) => _topics[id] ?? '',
      courseName: (id) => 'Operating Systems',
    );

Map<String, Object?> _item(
  int topicId, {
  String kind = 'changed',
  String? from = '2026-12-23',
  String? to = '2026-12-23',
  String? fromAction = 'review',
  String? toAction = 'review',
  int? fromMinutes = 5,
  int? toMinutes = 5,
  bool isFollowUp = false,
}) => <String, Object?>{
  'kind': kind,
  'course_id': 1,
  'topic_id': topicId,
  'is_follow_up': isFollowUp,
  'from_date': from,
  'to_date': to,
  'from_action': fromAction,
  'to_action': toAction,
  'from_minutes': fromMinutes,
  'to_minutes': toMinutes,
};

Map<String, Object?> _change({
  List<Map<String, Object?>> items = const <Map<String, Object?>>[],
  List<Map<String, Object?>> quiz = const <Map<String, Object?>>[],
  List<Map<String, Object?>> exams = const <Map<String, Object?>>[],
  Map<String, Object?>? minutes,
}) => <String, Object?>{
  'change_id': 4,
  'created_at': '2026-12-23T15:00:00Z',
  'reason': <String, Object?>{
    'quiz_results': quiz,
    'exam_changes': exams,
    'daily_minutes': minutes,
  },
  'items': items,
};

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
  });

  test('2/5 in Deadlocks: the minutes added there and the review moved', () {
    final text = _text(
      _change(
        quiz: <Map<String, Object?>>[
          <String, Object?>{
            'course_id': 1,
            'topic_id': 2,
            'correct': 2,
            'total': 5,
          },
        ],
        items: <Map<String, Object?>>[
          _item(2, toAction: 'practice', toMinutes: 20),
          _item(3, to: '2026-12-24'),
        ],
      ),
    );
    expect(
      text,
      'You got 2/5 in Deadlocks, so we added 15 min and we moved Trees '
      'review to tomorrow.',
    );
  });

  test('a move later in the week names the weekday', () {
    final text = _text(
      _change(
        quiz: <Map<String, Object?>>[
          <String, Object?>{
            'course_id': 1,
            'topic_id': 2,
            'correct': 1,
            'total': 3,
          },
        ],
        items: <Map<String, Object?>>[_item(3, to: '2026-12-31')],
      ),
    );
    expect(
      text,
      'You got 1/3 in Deadlocks, so we moved Trees review to Thursday.',
    );
  });

  test('a new exam date is the reason when no quiz touched the changes', () {
    final text = _text(
      _change(
        exams: <Map<String, Object?>>[
          <String, Object?>{'course_id': 1, 'exam_on': '2027-01-05'},
        ],
        items: <Map<String, Object?>>[
          _item(
            3,
            kind: 'added',
            from: null,
            fromAction: null,
            fromMinutes: null,
          ),
        ],
      ),
    );
    expect(
      text,
      'Your Operating Systems exam is now on Jan 5, so we added 5 min.',
    );
  });

  test('a new daily goal that only reorders says so', () {
    final text = _text(
      _change(
        minutes: <String, Object?>{'from': 60, 'to': 30},
        items: <Map<String, Object?>>[_item(3)],
      ),
    );
    expect(text, 'Your daily goal is now 30 min, so we reordered your tasks.');
  });

  test('no items, nothing to say', () {
    expect(_text(_change()), isNull);
  });

  test('Arabic reads as one sentence', () {
    final text = _text(
      _change(
        quiz: <Map<String, Object?>>[
          <String, Object?>{
            'course_id': 1,
            'topic_id': 2,
            'correct': 2,
            'total': 5,
          },
        ],
        items: <Map<String, Object?>>[
          _item(2, toAction: 'practice', toMinutes: 20),
          _item(3, to: '2026-12-24'),
        ],
      ),
      locale: 'ar',
    );
    expect(
      text,
      'جبت 2/5 في Deadlocks، فزوّدنا 15 دقيقة ونقلنا مراجعة Trees إلى بكرة.',
    );
  });
}
