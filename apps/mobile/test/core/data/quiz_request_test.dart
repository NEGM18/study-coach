import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/features/quiz/data/quiz_set_repository.dart';

void main() {
  test('a request survives the trip through its route', () {
    const request = QuizRequest(
      scope: QuizScope.topic,
      courseId: 3,
      topicIds: <int>[12, 14],
      count: 10,
    );
    final uri = Uri.parse(request.location);
    expect(uri.path, '/quiz/session');
    expect(QuizRequest.fromQuery(uri.queryParameters), request);
  });

  test('the API query uses the server names', () {
    const request = QuizRequest(
      scope: QuizScope.lecture,
      courseId: 1,
      lectureId: 7,
      count: 15,
    );
    expect(request.apiQuery, <String, dynamic>{
      'scope': 'lecture',
      'course_id': 1,
      'lecture_id': 7,
      'count': 15,
    });
  });

  test('placement is five questions on the course', () {
    final uri = Uri.parse(placementQuizLocation(4));
    final request = QuizRequest.fromQuery(uri.queryParameters);
    expect(request.scope, QuizScope.placement);
    expect(request.courseId, 4);
    expect(request.count, 5);
  });

  test('equal requests are equal, so they share one provider', () {
    const a = QuizRequest(scope: QuizScope.course, courseId: 1, count: 5);
    const b = QuizRequest(scope: QuizScope.course, courseId: 1, count: 5);
    const c = QuizRequest(scope: QuizScope.course, courseId: 1, count: 10);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });

  test('a quiz set says when there were fewer questions than asked', () {
    final set = QuizSet.fromJson(<String, Object?>{
      'requested': 10,
      'available': 3,
      'questions': <Object?>[
        <String, Object?>{
          'question_id': 1,
          'topic_id': 2,
          'stem': 'Why?',
          'choices': <String>['a', 'b'],
        },
      ],
    });
    expect(set.questions.single.stem, 'Why?');
    expect(set.isShort, isTrue);
  });

  test('demo quizzes keep to the chosen topic and count', () {
    final store = DemoStore();
    final topicId = demoQuestions.first.topicId;
    final body = store.quizQuestions(<String, dynamic>{
      'scope': 'topic',
      'course_id': demoCourseId,
      'topic_id': '$topicId',
      'count': 1,
    });
    final rows = (body['questions']! as List<Object?>).cast<Json>();
    expect(rows, hasLength(1));
    expect(rows.single['topic_id'], topicId);
  });
}
