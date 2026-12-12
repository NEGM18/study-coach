import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/quizzes/domain/models.dart';
import 'package:study_coach/features/quizzes/domain/quiz.dart';

import 'support/fake.dart';

void main() {
  late Fixture fake;
  setUp(() => fake = Fixture());
  tearDown(() => fake.api.close());

  test('normalizes base URL and passes current JWT on every request', () async {
    expect(
      AppConfig.apiRoot('https://example.org/api/v1/'),
      'https://example.org/api/v1',
    );
    await fake.api.list('/courses', (row) => row);
    expect(
      fake.calls.single.uri.toString(),
      'https://example.invalid/api/v1/courses',
    );
    expect(fake.calls.single.headers['Authorization'], 'Bearer test-token');
  });
  test('typed failures do not expose the server response', () async {
    fake.problems['/courses'] = 403;
    await expectLater(
      fake.api.get('/courses'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
  });
  test('exam query repeats the topic parameter', () async {
    await fake.api.get(
      '/courses/1/readiness',
      query: {
        'topic_ids': ['1', '3'],
      },
    );
    expect(fake.calls.single.uri.queryParametersAll['topic_ids'], ['1', '3']);
  });
  test('network retry reuses the exact same selection and order', () async {
    fake.networkFailures = 1;
    final questions = await fake.api.list(
      '/lectures/5/questions',
      Question.fromJson,
    );
    final quiz = QuizController(fake.api, [...questions, ...questions]);
    addTearDown(quiz.dispose);
    await Future.wait([quiz.answer(1), quiz.answer(0)]);
    expect(fake.attempts, hasLength(2));
    expect(fake.attempts.first, fake.attempts.last);
    expect(quiz.grade, isFalse);
    quiz.next();
    await quiz.answer(0);
    expect(
      fake.attempts.last['attempt_order'] as int,
      greaterThan(fake.attempts.first['attempt_order'] as int),
    );
    expect(quiz.correct, 1);
  });
  test('no automatic retry of rejected submissions', () async {
    fake.problems['/quiz-attempts'] = 409;
    final quiz = QuizController(
      fake.api,
      await fake.api.list('/lectures/5/questions', Question.fromJson),
    );
    addTearDown(quiz.dispose);
    await quiz.answer(1);
    expect(quiz.error?.status, 409);
    expect(quiz.grade, isNull);
    expect(fake.attempts, hasLength(1));
  });
}
