import 'package:flutter/foundation.dart' show immutable;

/// What a new quiz asks about, sent to `GET /quiz-questions`.
enum QuizScope {
  /// One lecture's questions.
  lecture,

  /// One or more topics of a course.
  topic,

  /// The whole course, spread over its topics.
  course,

  /// Five questions, one per topic, to give a first score.
  placement,
}

/// The question counts the start screen offers.
const List<int> quizCountChoices = <int>[5, 10, 15];

/// A full course quiz is as long as the longest choice.
const int courseQuizCount = 15;

/// A placement quiz always has five questions.
const int placementQuizCount = 5;

/// The route of a course's 5-question placement quiz.
String placementQuizLocation(int courseId) => QuizRequest(
  scope: QuizScope.placement,
  courseId: courseId,
  count: placementQuizCount,
).location;

/// One quiz request. A value type, so it can key a provider family.
@immutable
class QuizRequest {
  const new({
    required this.scope,
    this.courseId,
    this.lectureId,
    this.topicIds = const <int>[],
    this.count,
  });

  /// Reads the `/quiz/session` query: `scope`, `course`, `lecture`,
  /// `topic` (comma separated) and `count`.
  factory fromQuery(Map<String, String> query) {
    final scope = QuizScope.values.firstWhere(
      (scope) => scope.name == query['scope'],
      orElse: () => QuizScope.course,
    );
    return QuizRequest(
      scope: scope,
      courseId: int.tryParse(query['course'] ?? ''),
      lectureId: int.tryParse(query['lecture'] ?? ''),
      topicIds: <int>[
        for (final part in (query['topic'] ?? '').split(','))
          ?int.tryParse(part.trim()),
      ],
      count: int.tryParse(query['count'] ?? ''),
    );
  }

  final QuizScope scope;
  final int? courseId;
  final int? lectureId;
  final List<int> topicIds;

  /// How many questions; null keeps the server's default (5), or, for the
  /// old one-lecture route, all of the lecture's questions.
  final int? count;

  /// The app route that opens this quiz.
  String get location {
    final query = <String, String>{
      'scope': scope.name,
      if (courseId != null) 'course': '$courseId',
      if (lectureId != null) 'lecture': '$lectureId',
      if (topicIds.isNotEmpty) 'topic': topicIds.join(','),
      if (count != null) 'count': '$count',
    };
    return Uri(path: '/quiz/session', queryParameters: query).toString();
  }

  /// Query parameters of `GET /quiz-questions`.
  Map<String, dynamic> get apiQuery => <String, dynamic>{
    'scope': scope.name,
    if (courseId != null) 'course_id': courseId,
    if (lectureId != null) 'lecture_id': lectureId,
    if (topicIds.isNotEmpty) 'topic_id': topicIds.join(','),
    if (count != null) 'count': count,
  };

  @override
  bool operator ==(Object other) =>
      other is QuizRequest &&
      other.scope == scope &&
      other.courseId == courseId &&
      other.lectureId == lectureId &&
      other.count == count &&
      _sameIds(other.topicIds, topicIds);

  @override
  int get hashCode =>
      Object.hash(scope, courseId, lectureId, count, Object.hashAll(topicIds));
}

bool _sameIds(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
