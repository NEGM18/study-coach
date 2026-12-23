// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
import 'dart:math';

import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_week.dart';
import 'package:study_coach/core/network/api_exception.dart';

/// Target mastery and minutes per action, copied from ml/knowledge/configs/study_plan.yaml.
const double demoTargetMastery = 0.75;

/// Days until a card in box 1 to 5 is due again, as the API counts them.
const List<int> demoReviewDays = <int>[1, 3, 7, 14, 30];

const Map<String, int> demoActionMinutes = <String, int>{
  'assess': 10,
  'practice': 20,
  'review': 5,
};

class _Upload {
  const new(this.lecture, this.uploadedAt);

  final Json lecture;
  final DateTime uploadedAt;
}

/// In-memory SIMULATED backend for demo mode.
///
/// It keeps answers and uploads for the app session so the flow feels real:
/// a quiz changes mastery, readiness and the study plan, and an upload moves
/// from pending to processing to done. Mastery here is a simple smoothed
/// accuracy, (correct + 1) / (answered + 2), not model A.
class DemoStore {
  new({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    demoSeedAnswers.forEach((topicId, answers) {
      _answers[topicId] = <bool>[...answers];
    });
  }

  static const Duration pendingFor = Duration(seconds: 4);
  static const Duration processingFor = Duration(seconds: 10);

  final DateTime Function() _clock;
  final Map<int, List<bool>> _answers = <int, List<bool>>{};
  final Map<int, _Upload> _uploads = <int, _Upload>{};
  final Map<Object?, Json> _cardReviews = <Object?, Json>{};
  final Random _random = Random();
  int _nextLectureId = 9001;
  int _nextAttemptId = 1;
  int _nextJobId = 5001;

  // The last week plan shown, and quiz answers since, to say why it changed.
  List<Json>? _lastWeek;
  int? _lastDailyMinutes;
  Map<int, DateTime> _lastExams = const <int, DateTime>{};
  final List<(int, bool)> _answersSinceWeek = <(int, bool)>[];
  Json? _lastChange;
  int _nextChangeId = 1;

  final List<Json> _extraCourses = <Json>[];
  final Set<int> _readNotices = <int>{};

  List<Json> courses() => <Json>[...demoCourses, ..._extraCourses];

  /// A subject the student added while the API was unreachable.
  Json createCourse(String name) {
    final course = <String, Object?>{
      'course_id': 100 + _extraCourses.length,
      'code': 'NEW${_extraCourses.length + 1}',
      'name': name.trim(),
      'name_ar': name.trim(),
      'description': '',
      'is_member': true,
    };
    _extraCourses.add(course);
    return course;
  }

  /// SIMULATED invite codes (offline demo only): DEMO plus the course id.
  Json courseInvite(int courseId) {
    final code = 'DEMO${courseId.toString().padLeft(4, '0')}';
    return <String, Object?>{
      'course_id': courseId,
      'code': code,
      'url': 'studycoach://app/join/$code',
    };
  }

  Json inviteCourse(String code) {
    final normalized = code.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    for (final course in courses()) {
      final courseId = course['course_id'] as int? ?? 0;
      if (courseInvite(courseId)['code'] == normalized) {
        return <String, Object?>{...course, 'invite_code': normalized};
      }
    }
    throw const ApiException(
      kind: ApiErrorKind.badResponse,
      statusCode: 404,
      message: 'Invite not found',
    );
  }

  Json joinByInvite(String code) => <String, Object?>{
    'course_id': inviteCourse(code)['course_id'],
    'role': 'student',
  };

  List<Json> topics(int courseId) => demoTopics(courseId);

  /// `GET /notifications`: the sample notices, with the ones read this
  /// session marked read.
  Json notifications() {
    final items = <Json>[
      for (final row in demoNotices(_clock()))
        <String, Object?>{
          ...row,
          if (_readNotices.contains(row['notification_id']))
            'read_at': _clock().toUtc().toIso8601String(),
        },
    ];
    return <String, Object?>{
      'items': items,
      'unread_count': items.where((row) => row['read_at'] == null).length,
      'is_available': true,
    };
  }

  /// `POST /notifications/read`: [ids] or, when null, every notice.
  Json markNoticesRead(List<int>? ids) {
    _readNotices.addAll(
      ids ??
          <int>[
            for (final row in demoNotices(_clock()))
              row['notification_id']! as int,
          ],
    );
    return <String, Object?>{
      'unread_count': notifications()['unread_count'],
      'is_available': true,
    };
  }

  List<Json> lectures(int courseId) => <Json>[
    for (final lecture in demoSeedLectures)
      if (lecture['course_id'] == courseId) lecture,
    for (final lectureId in _uploads.keys)
      if (_uploads[lectureId]!.lecture['course_id'] == courseId)
        lecture(lectureId),
  ];

  Json lecture(int lectureId) {
    final upload = _uploads[lectureId];
    if (upload != null) {
      return <String, Object?>{
        ...upload.lecture,
        'status': _uploadStatus(upload),
      };
    }
    return demoSeedLectures.firstWhere(
      (lecture) => lecture['lecture_id'] == lectureId,
      orElse: () => <String, Object?>{
        ...demoSeedLectures.first,
        'lecture_id': lectureId,
      },
    );
  }

  String _uploadStatus(_Upload upload) {
    final elapsed = _clock().difference(upload.uploadedAt);
    if (elapsed < pendingFor) {
      return 'pending';
    }
    if (elapsed < pendingFor + processingFor) {
      return 'processing';
    }
    return 'done';
  }

  Json enqueueLecture({
    required int courseId,
    required String title,
    required String sourceType,
  }) {
    final lectureId = _nextLectureId++;
    _uploads[lectureId] = _Upload(<String, Object?>{
      'lecture_id': lectureId,
      'course_id': courseId,
      'title': title,
      'source_type': sourceType,
      'status': 'pending',
      'created_at': _clock().toUtc().toIso8601String(),
    }, _clock());
    return <String, Object?>{
      'lecture_id': lectureId,
      'job_id': _nextJobId++,
      'status': 'pending',
    };
  }

  /// Every finished lecture shows the sample summary in demo mode.
  Json summary(int lectureId) => <String, Object?>{
    'lecture_id': lectureId,
    'points': demoSummaryPoints,
    'updated_at': demoCreatedAt,
  };

  List<Json> transcript(int lectureId) => demoTranscript;

  List<Json> questions(int lectureId) => <Json>[
    for (final question in demoQuestions) question.toJson(),
  ];

  /// A new quiz like `GET /quiz-questions`, drawn from the sample questions:
  /// the chosen topics when the sample has them, five for placement.
  Json quizQuestions(Map<String, dynamic> query) {
    final wanted = <int>{
      for (final part in '${query['topic_id'] ?? ''}'.split(','))
        ?int.tryParse(part),
    };
    final matching = <DemoQuestion>[
      for (final question in demoQuestions)
        if (wanted.isEmpty || wanted.contains(question.topicId)) question,
    ];
    final pool = matching.isEmpty ? demoQuestions : matching;
    final count = query['count'] is int ? query['count']! as int : 5;
    final picked = <DemoQuestion>[...pool]..shuffle(_random);
    return <String, Object?>{
      'scope': query['scope'],
      'course_id': query['course_id'],
      'requested': count,
      'available': pool.length,
      'questions': <Json>[
        for (final question in picked.take(count)) question.toJson(),
      ],
    };
  }

  /// Every finished lecture shows the sample deck in demo mode, with the
  /// picks made on it this session.
  List<Json> flashcards(int lectureId) => <Json>[
    for (final card in demoFlashcards) _withReview(card),
  ];

  /// Keeps a pick like `POST /flashcards/{id}/reviews`: "review again" is due
  /// tomorrow, each "I know it" moves the card up a box (1, 3, 7, 14, 30 days).
  Json reviewFlashcard(int cardId, {required bool isKnown}) {
    final previous = _cardReviews[cardId];
    final previousBox = previous?['box'] as int? ?? 1;
    final box = isKnown ? (previousBox + 1).clamp(1, 5) : 1;
    final now = _clock();
    final dueOn = DateTime(
      now.year,
      now.month,
      now.day + demoReviewDays[box - 1],
    );
    final review = <String, Object?>{
      'box': box,
      'is_known': isKnown,
      'due_on': _isoDay(dueOn),
      'review_count': (previous?['review_count'] as int? ?? 0) + 1,
    };
    _cardReviews[cardId] = review;
    return <String, Object?>{
      'card_id': cardId,
      'review': review,
      'is_due': false,
    };
  }

  /// Sample cards picked this session that are due today, like
  /// `GET /flashcards/due`.
  List<Json> dueFlashcards() => <Json>[
    for (final card in flashcards(demoLectureId))
      if (card['is_due'] == true)
        <String, Object?>{
          ...card,
          'lecture_id': demoLectureId,
          'lecture_title': 'Lecture 3: Binary Search Trees',
        },
  ];

  Json _withReview(Json card) {
    final review = _cardReviews[card['card_id']];
    final dueOn = review?['due_on'] as String?;
    return <String, Object?>{
      ...card,
      'review': review,
      'is_due': dueOn != null && dueOn.compareTo(_isoDay(_clock())) <= 0,
    };
  }

  static String _isoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  /// Grades one answer like `POST /quiz-attempts` and updates mastery.
  Json recordAttempt(Json request) {
    final questionId = request['question_id']! as int;
    final question = demoQuestions.firstWhere(
      (question) => question.questionId == questionId,
      orElse: () => demoQuestions.first,
    );
    final isCorrect = request['selected_index'] == question.correctIndex;
    _answers.putIfAbsent(question.topicId, () => <bool>[]).add(isCorrect);
    _answersSinceWeek.add((question.topicId, isCorrect));
    return <String, Object?>{
      'attempt_id': _nextAttemptId++,
      'topic_id': question.topicId,
      'question_id': question.questionId,
      'attempt_order': request['attempt_order'],
      'is_correct': isCorrect,
      'job_id': _nextJobId++,
      ...question.feedbackJson(),
    };
  }

  double? _mastery(int topicId) {
    final answers = _answers[topicId];
    if (answers == null || answers.isEmpty) {
      return null;
    }
    final correct = answers.where((isCorrect) => isCorrect).length;
    return (correct + 1) / (answers.length + 2);
  }

  List<int> _topicIds(int courseId) => <int>[
    for (final topic in demoTopics(courseId)) topic['topic_id']! as int,
  ];

  List<Json> mastery(int courseId) => <Json>[
    for (final topicId in _topicIds(courseId))
      if (_mastery(topicId) case final mastery?)
        <String, Object?>{
          'topic_id': topicId,
          'mastery': mastery,
          'updated_at': _clock().toUtc().toIso8601String(),
        },
  ];

  /// One topic like `GET /courses/{cid}/topics/{tid}`: the smoothed accuracy
  /// after each answer this session, and the sample lecture's lines on it.
  Json topicDetail(int courseId, int topicId) {
    final topic = demoTopics(courseId).firstWhere(
      (row) => row['topic_id'] == topicId,
      orElse: () => <String, Object?>{
        'topic_id': topicId,
        'course_id': courseId,
        'name': '',
      },
    );
    final answers = _answers[topicId] ?? const <bool>[];
    final now = _clock().toUtc();
    final history = <Json>[
      for (var i = 1; i <= answers.length; i++)
        <String, Object?>{
          'mastery': (answers.take(i).where((a) => a).length + 1) / (i + 2),
          'recorded_at': now
              .subtract(Duration(hours: answers.length - i))
              .toIso8601String(),
        },
    ];
    return <String, Object?>{
      ...topic,
      'mastery': _mastery(topicId),
      'history': history,
      'change': history.isEmpty
          ? null
          : <String, Object?>{
              'from': history.first['mastery'],
              'to': history.last['mastery'],
            },
      'attempts': answers.length,
      'correct': answers.where((a) => a).length,
      'quotes': <Json>[
        for (final chunk
            in demoTranscript
                .where((row) => row['topic_id'] == topicId)
                .take(3))
          <String, Object?>{
            'chunk_id': chunk['chunk_id'],
            'lecture_id': demoLectureId,
            'lecture_title': 'Lecture 3: Binary Search Trees',
            'text': chunk['text'],
            'start_s': chunk['start_s'],
            'slide_no': null,
          },
      ],
    };
  }

  /// Same rule as ml_core/knowledge/readiness.py: average of assessed
  /// topics, coverage reported separately, score null when none assessed.
  Json readiness(int courseId, List<int> topicIds) {
    final requested = topicIds.isEmpty ? _topicIds(courseId) : topicIds;
    final scores = <double>[
      for (final topicId in requested.toSet()) ?_mastery(topicId),
    ];
    final topicCount = requested.toSet().length;
    return <String, Object?>{
      'score': scores.isEmpty
          ? null
          : scores.reduce((a, b) => a + b) / scores.length,
      'coverage': topicCount == 0 ? 0.0 : scores.length / topicCount,
      'assessed_topic_count': scores.length,
      'topic_count': topicCount,
    };
  }

  /// Same ordering as ml_core/knowledge/study_plan.py.
  List<Json> studyPlan(int courseId) {
    final topicIds = _topicIds(courseId);
    final readiness = this.readiness(courseId, topicIds);
    final unassessed =
        ((readiness['score'] as double?) ?? 0) *
        (readiness['coverage']! as double);
    double rank(int topicId) => _mastery(topicId) ?? unassessed;
    final ordered = [...topicIds]
      ..sort((a, b) {
        final byScore = rank(a).compareTo(rank(b));
        if (byScore != 0) {
          return byScore;
        }
        final byAssessed = (_mastery(a) != null ? 1 : 0).compareTo(
          _mastery(b) != null ? 1 : 0,
        );
        return byAssessed != 0 ? byAssessed : a.compareTo(b);
      });
    return <Json>[
      for (final (index, topicId) in ordered.indexed)
        _planItem(index + 1, topicId),
    ];
  }

  Json _planItem(int position, int topicId) {
    final mastery = _mastery(topicId);
    final action = mastery == null
        ? 'assess'
        : mastery < demoTargetMastery
        ? 'practice'
        : 'review';
    return <String, Object?>{
      'topic_id': topicId,
      'position': position,
      'action': action,
      'minutes': demoActionMinutes[action],
      'mastery': mastery,
      'updated_at': _clock().toUtc().toIso8601String(),
    };
  }

  /// The plan as days, like `GET /study-plan/week`, with the latest change
  /// and its reason when the student's answers, exam dates or daily goal
  /// moved it.
  Json weekPlan({
    required List<int> courseIds,
    required Map<int, DateTime> examDates,
    required int dailyMinutes,
  }) {
    final now = _clock();
    final today = demoDay(now);
    final days = demoBuildWeek(
      plans: <int, List<Json>>{
        for (final courseId in courseIds) courseId: studyPlan(courseId),
      },
      examDates: examDates,
      today: now,
      dailyMinutes: dailyMinutes,
    );
    final before = _lastWeek;
    if (before != null) {
      final items = demoDiffWeeks(before, days, today);
      final reason = _weekReason(examDates, dailyMinutes);
      if (items.isNotEmpty && reason != null) {
        _lastChange = <String, Object?>{
          'change_id': _nextChangeId++,
          'created_at': now.toUtc().toIso8601String(),
          'reason': reason,
          'items': items,
        };
        _answersSinceWeek.clear();
      }
    }
    _lastWeek = days;
    _lastDailyMinutes = dailyMinutes;
    _lastExams = Map<int, DateTime>.of(examDates);
    return <String, Object?>{
      'today': today,
      'daily_minutes': dailyMinutes,
      'days': days,
      'change': _lastChange,
    };
  }

  Json? _weekReason(Map<int, DateTime> examDates, int dailyMinutes) {
    final courseOfTopic = <int, int>{
      for (final course in courses())
        for (final topic in demoTopics(course['course_id']! as int))
          topic['topic_id']! as int: course['course_id']! as int,
    };
    final results = <int, (int, int)>{};
    for (final (topicId, isCorrect) in _answersSinceWeek) {
      final (correct, total) = results[topicId] ?? (0, 0);
      results[topicId] = (correct + (isCorrect ? 1 : 0), total + 1);
    }
    final quiz =
        <Json>[
          for (final MapEntry(key: topicId, value: (correct, total))
              in results.entries)
            <String, Object?>{
              'course_id': courseOfTopic[topicId] ?? 0,
              'topic_id': topicId,
              'correct': correct,
              'total': total,
            },
        ]..sort(
          (a, b) => ((a['correct']! as int) / (a['total']! as int)).compareTo(
            (b['correct']! as int) / (b['total']! as int),
          ),
        );
    final exams = <Json>[
      for (final courseId in <int>{...examDates.keys, ..._lastExams.keys})
        if (examDates[courseId] != _lastExams[courseId])
          <String, Object?>{
            'course_id': courseId,
            'exam_on': examDates[courseId] == null
                ? null
                : demoDay(examDates[courseId]!),
          },
    ];
    final previous = _lastDailyMinutes;
    final minutes = previous != null && previous != dailyMinutes
        ? <String, Object?>{'from': previous, 'to': dailyMinutes}
        : null;
    if (quiz.isEmpty && exams.isEmpty && minutes == null) {
      return null;
    }
    return <String, Object?>{
      'quiz_results': quiz,
      'exam_changes': exams,
      'daily_minutes': minutes,
    };
  }
}
