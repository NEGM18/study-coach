import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/student_profile.dart';
import 'package:study_coach/core/data/student_school.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';

/// Answers like the Edge Function and remembers every call.
class _FakeApi extends Fake implements StudyCoachApi {
  final calls = <String>[];
  Json profile = <String, Object?>{};
  Exception? failure;
  int forbiddenExamSaves = 0;
  Json stats = <String, Object?>{
    'studied_on': '2026-12-23',
    'streak_days': 4,
    'studied_today': true,
    'weekly_minutes': <int>[0, 10, 0, 30, 0, 20, 25],
  };

  void _maybeFail() {
    if (failure case final error?) {
      throw error;
    }
  }

  @override
  Future<Json> getProfile() async {
    calls.add('GET /me');
    _maybeFail();
    return profile;
  }

  @override
  Future<Json> updateProfile(Json changes) async {
    calls.add('PATCH /me $changes');
    _maybeFail();
    return profile;
  }

  @override
  Future<Json> setExamDate(int courseId, String examOn) async {
    calls.add('PUT /exam-dates/$courseId $examOn');
    if (forbiddenExamSaves > 0) {
      forbiddenExamSaves--;
      throw const ApiException(
        kind: ApiErrorKind.badResponse,
        message: 'Course membership required',
        statusCode: 403,
      );
    }
    _maybeFail();
    return <String, Object?>{'course_id': courseId, 'exam_on': examOn};
  }

  @override
  Future<Json> clearExamDate(int courseId) async {
    calls.add('DELETE /exam-dates/$courseId');
    _maybeFail();
    return <String, Object?>{'course_id': courseId};
  }

  @override
  Future<Json> joinCourse(int courseId) async {
    calls.add('POST /courses/$courseId/join');
    return <String, Object?>{'course_id': courseId, 'role': 'student'};
  }

  @override
  Future<Json> addStudySession({
    required String source,
    required String sourceKey,
    int? courseId,
    int minutes = 0,
  }) async {
    calls.add('POST /study-sessions $source $sourceKey $courseId $minutes');
    _maybeFail();
    return stats;
  }

  Json quizHistory = <String, Object?>{
    'quiz_count': 14,
    'question_count': 100,
    'correct_count': 71,
    'accuracy': 0.71,
    'items': <Object?>[
      <String, Object?>{
        'result_id': 9,
        'course_id': 2,
        'lecture_id': 6,
        'title': 'Lecture 6',
        'question_count': 5,
        'correct_count': 4,
        'finished_at': '2026-12-22T10:00:00Z',
      },
      'broken row',
    ],
  };

  @override
  Future<Json> addQuizResult({
    required int courseId,
    required String title,
    required int questionCount,
    required int correctCount,
    required String sourceKey,
    int? lectureId,
    int? elapsedSeconds,
  }) async {
    calls.add(
      'POST /quiz-results $courseId $lectureId $correctCount/$questionCount '
      '$elapsedSeconds $sourceKey',
    );
    _maybeFail();
    return <String, Object?>{
      'quiz_count': 15,
      'question_count': 105,
      'correct_count': 75,
    };
  }

  @override
  Future<Json> getQuizResults({int? courseId, int limit = 50}) async {
    calls.add('GET /quiz-results');
    _maybeFail();
    return quizHistory;
  }

  @override
  Future<Json> removeStudySession({
    required String source,
    required String sourceKey,
  }) async {
    calls.add('DELETE /study-sessions $source $sourceKey');
    _maybeFail();
    return <String, Object?>{
      ...stats,
      'streak_days': 3,
      'studied_today': false,
    };
  }
}

const _serverError = ApiException(
  kind: ApiErrorKind.badResponse,
  message: 'Backend temporarily unavailable',
  statusCode: 503,
);

ProviderContainer _container(_FakeApi api, {bool hasAccount = true}) {
  final container = ProviderContainer(
    overrides: [studyCoachApiProvider.overrideWithValue(api)],
  );
  addTearDown(container.dispose);
  final session = container.read(sessionProvider.notifier);
  if (hasAccount) {
    session.startAccount(name: 'Mona', email: 'mona@example.com');
  } else {
    session.signIn(name: 'Mona', email: 'mona@example.com');
  }
  return container;
}

const _item = PlanItem(
  topicId: 14,
  position: 1,
  action: PlanAction.practice,
  minutes: 20,
  mastery: 0.4,
);

void main() {
  test('a real account starts with no streak until the server says', () {
    final container = _container(_FakeApi());
    final session = container.read(sessionProvider);
    expect(session.streakDays, 0);
    expect(session.examDates, isEmpty);
    expect(session.hasServerAccount, isTrue);
  });

  test('loads name, daily time, exam dates and streak from GET /me', () async {
    final api = _FakeApi()
      ..profile = <String, Object?>{
        'user_id': 'u1',
        'display_name': 'منى أحمد',
        'locale': 'ar',
        'daily_minutes': 45,
        'streak_days': 6,
        'studied_today': true,
        'weekly_minutes': <int>[10, 0, 20, 30, 0, 15, 40],
        'exam_dates': <Json>[
          <String, Object?>{'course_id': 2, 'exam_on': '2027-01-15'},
          <String, Object?>{'course_id': 3, 'exam_on': 'not a date'},
        ],
      };
    final container = _container(api);

    await container.read(profileSyncProvider).loadFromServer();

    final session = container.read(sessionProvider);
    expect(session.userName, 'منى أحمد');
    expect(session.dailyMinutes, 45);
    expect(session.streakDays, 6);
    expect(session.hasStudiedToday, isTrue);
    expect(session.weeklyMinutes, <int>[10, 0, 20, 30, 0, 15, 40]);
    expect(session.examDates, <int, DateTime>{2: DateTime(2027, 1, 15)});
    expect(api.calls, <String>['GET /me']);
  });

  test('saves the sign-up name when the server has no name yet', () async {
    final api = _FakeApi()
      ..profile = <String, Object?>{'user_id': 'u1', 'display_name': ''};
    final container = _container(api);

    await container.read(profileSyncProvider).loadFromServer();

    expect(container.read(sessionProvider).userName, 'Mona');
    expect(api.calls.last, 'PATCH /me {display_name: Mona}');
  });

  test('an empty (offline demo) profile changes nothing', () async {
    final container = _container(_FakeApi());
    final before = container.read(sessionProvider);

    await container.read(profileSyncProvider).loadFromServer();

    expect(container.read(sessionProvider).userName, before.userName);
    expect(container.read(sessionProvider).streakDays, before.streakDays);
  });

  test('saves an exam date as a plain day', () async {
    final api = _FakeApi();
    final container = _container(api);

    final isSaved = await container
        .read(profileSyncProvider)
        .setExamDate(2, DateTime(2027, 1, 5, 18, 30));

    expect(isSaved, isTrue);
    expect(api.calls, <String>['PUT /exam-dates/2 2027-01-05']);
    expect(container.read(sessionProvider).examDates[2], DateTime(2027, 1, 5));
  });

  test('puts the old exam date back when the server fails', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);
    await sync.setExamDate(2, DateTime(2027, 1, 5));

    api.failure = _serverError;
    final isSaved = await sync.setExamDate(2, DateTime(2027, 2, 2));

    expect(isSaved, isFalse);
    expect(container.read(sessionProvider).examDates[2], DateTime(2027, 1, 5));
  });

  test('a new date that fails is removed again', () async {
    final api = _FakeApi()..failure = _serverError;
    final container = _container(api);

    final isSaved = await container
        .read(profileSyncProvider)
        .setExamDate(4, DateTime(2027, 1, 5));

    expect(isSaved, isFalse);
    expect(container.read(sessionProvider).examDates, isEmpty);
  });

  test('joins the course and tries again when the date is refused', () async {
    final api = _FakeApi()..forbiddenExamSaves = 1;
    final container = _container(api);

    final isSaved = await container
        .read(profileSyncProvider)
        .setExamDate(2, DateTime(2027, 1, 5));

    expect(isSaved, isTrue);
    expect(api.calls, <String>[
      'PUT /exam-dates/2 2027-01-05',
      'POST /courses/2/join',
      'PUT /exam-dates/2 2027-01-05',
    ]);
  });

  test('removes an exam date on the server', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);
    await sync.setExamDate(2, DateTime(2027, 1, 5));

    expect(await sync.clearExamDate(2), isTrue);

    expect(api.calls.last, 'DELETE /exam-dates/2');
    expect(container.read(sessionProvider).examDates, isEmpty);
  });

  test('a checked plan task counts toward the streak', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);

    await sync.toggleTask(2, _item);

    var session = container.read(sessionProvider);
    expect(session.doneTaskKeys, contains('2-14-practice'));
    expect(session.streakDays, 4);
    expect(session.hasStudiedToday, isTrue);
    expect(session.weeklyMinutes.last, 25);
    expect(api.calls.last, 'POST /study-sessions plan_task 2-14-practice 2 20');

    await sync.toggleTask(2, _item);

    session = container.read(sessionProvider);
    expect(session.doneTaskKeys, isNot(contains('2-14-practice')));
    expect(session.streakDays, 3);
    expect(session.hasStudiedToday, isFalse);
    expect(api.calls.last, 'DELETE /study-sessions plan_task 2-14-practice');
  });

  test('a plan task stays checked when the server is down', () async {
    final api = _FakeApi()..failure = _serverError;
    final container = _container(api);

    await container.read(profileSyncProvider).toggleTask(2, _item);

    final session = container.read(sessionProvider);
    expect(session.doneTaskKeys, contains('2-14-practice'));
    expect(session.streakDays, 0);
  });

  test('a finished quiz counts its minutes', () async {
    final api = _FakeApi();
    final container = _container(api);
    final record = QuizRecord(
      courseId: 2,
      title: 'Lecture 5',
      correct: 4,
      total: 5,
      finishedAt: DateTime.fromMillisecondsSinceEpoch(1000),
    );

    await container
        .read(profileSyncProvider)
        .finishQuiz(
          record,
          elapsed: const Duration(minutes: 6, seconds: 5),
          lectureId: 29,
        );

    expect(container.read(sessionProvider).quizHistory.single, record);
    expect(api.calls, <String>[
      'POST /study-sessions quiz lecture-29-1000 2 7',
      'POST /quiz-results 2 29 4/5 365 lecture-29-1000',
    ]);
    expect(container.read(sessionProvider).streakDays, 4);
    expect(container.read(sessionProvider).quizCount, 15);
    expect(container.read(sessionProvider).quizAccuracy, 75 / 105);
  });

  test('loads the quiz history and its totals from the server', () async {
    final api = _FakeApi();
    final container = _container(api);
    await container.read(profileSyncProvider).loadQuizHistory();
    final session = container.read(sessionProvider);
    expect(api.calls, <String>['GET /quiz-results']);
    expect(session.quizCount, 14);
    expect(session.quizAccuracy, closeTo(0.71, 1e-9));
    expect(session.quizHistory.single.title, 'Lecture 6');
    expect(session.quizHistory.single.correct, 4);
  });

  test(
    'a finished quiz still counts locally when the history save fails',
    () async {
      final api = _FakeApi()..failure = _serverError;
      final container = _container(api);
      final record = QuizRecord(
        courseId: 2,
        title: 'Lecture 5',
        correct: 2,
        total: 4,
        finishedAt: DateTime.fromMillisecondsSinceEpoch(2000),
      );
      await container
          .read(profileSyncProvider)
          .finishQuiz(record, elapsed: const Duration(minutes: 2));
      final session = container.read(sessionProvider);
      expect(session.quizHistory.single, record);
      expect(session.quizCount, 1);
      expect(session.quizAccuracy, 0.5);
    },
  );

  test('a local sign-in keeps everything on the phone', () async {
    final api = _FakeApi();
    final container = _container(api, hasAccount: false);
    final sync = container.read(profileSyncProvider);

    await sync.loadFromServer();
    await sync.setExamDate(2, DateTime(2027, 1, 5));
    await sync.setDailyMinutes(30);
    await sync.setDisplayName('Ali');
    await sync.toggleTask(2, _item);

    expect(api.calls, isEmpty);
    final session = container.read(sessionProvider);
    expect(session.examDates[2], DateTime(2027, 1, 5));
    expect(session.dailyMinutes, 30);
    expect(session.userName, 'Ali');
  });

  test('saves the daily time and puts it back on failure', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);

    expect(await sync.setDailyMinutes(90), isTrue);
    expect(api.calls.last, 'PATCH /me {daily_minutes: 90}');

    api.failure = _serverError;
    expect(await sync.setDailyMinutes(30), isFalse);
    expect(container.read(sessionProvider).dailyMinutes, 90);
  });

  test('saves a trimmed name and refuses an empty one', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);

    expect(await sync.setDisplayName('  Mona   Adel '), isTrue);
    expect(container.read(sessionProvider).userName, 'Mona Adel');
    expect(api.calls.last, 'PATCH /me {display_name: Mona Adel}');
    expect(await sync.setDisplayName('   '), isFalse);
  });

  test('loads the university and faculty from GET /me', () async {
    final api = _FakeApi()
      ..profile = <String, Object?>{
        'user_id': 'u1',
        'display_name': 'Mona',
        'university': 'New Mansoura University',
        'faculty': 'Engineering',
      };
    final container = _container(api);

    await container.read(profileSyncProvider).loadFromServer();

    expect(
      container.read(studentSchoolProvider).label,
      'New Mansoura University · Engineering',
    );
  });

  test('saves the school trimmed and puts it back on failure', () async {
    final api = _FakeApi();
    final container = _container(api);
    final sync = container.read(profileSyncProvider);

    expect(
      await sync.setSchool(university: '  New  Mansoura ', faculty: 'AI '),
      isTrue,
    );
    expect(api.calls.last, 'PATCH /me {university: New Mansoura, faculty: AI}');
    expect(container.read(studentSchoolProvider).label, 'New Mansoura · AI');

    api.failure = _serverError;
    expect(await sync.setSchool(university: 'Cairo', faculty: ''), isFalse);
    expect(container.read(studentSchoolProvider).university, 'New Mansoura');
  });

  test('a school with only one part shows just that part', () {
    expect(const StudentSchool(faculty: 'Engineering').label, 'Engineering');
    expect(const StudentSchool().isEmpty, isTrue);
  });

  group('wire helpers', () {
    test('exam days read and write as YYYY-MM-DD', () {
      expect(examDayFromJson('2027-01-05'), DateTime(2027, 1, 5));
      expect(examDayFromJson('05/01/2027'), isNull);
      expect(examDayFromJson(null), isNull);
      expect(examDayToJson(DateTime(2027, 1, 5, 23, 59)), '2027-01-05');
    });

    test('a week is always 7 numbers', () {
      expect(weekFromJson(<Object?>[5, 'x', 2.6]), <int>[5, 0, 2, 0, 0, 0, 0]);
      expect(weekFromJson(null), List<int>.filled(7, 0));
    });

    test('quiz minutes round up and stay in range', () {
      expect(quizMinutes(const Duration(seconds: 20)), 1);
      expect(quizMinutes(const Duration(minutes: 3, seconds: 1)), 4);
      expect(quizMinutes(const Duration(hours: 20)), 600);
    });
  });
}
