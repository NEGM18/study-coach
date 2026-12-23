import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/quick_session/data/quick_session_repository.dart';
import 'package:study_coach/features/quick_session/domain/quick_session_plan.dart';

void main() {
  group('questionsForMinutes', () {
    test('two minutes is three questions', () {
      expect(questionsForMinutes(2), 3);
    });

    test('stays between one and ten', () {
      expect(questionsForMinutes(0), 1);
      expect(questionsForMinutes(60), 10);
    });
  });

  group('planQuickSession', () {
    test('picks the weakest course', () {
      final plan = planQuickSession(
        courseIds: <int>[1, 2, 3],
        averageByCourse: <int, double>{1: 0.8, 2: 0.3, 3: 0.6},
        minutes: 2,
      );
      expect(plan?.courseId, 2);
      expect(plan?.questionCount, 3);
    });

    test('a course with no mastery yet counts as halfway', () {
      final plan = planQuickSession(
        courseIds: <int>[1, 2],
        averageByCourse: <int, double>{1: 0.7},
        minutes: 2,
      );
      expect(plan?.courseId, 2);
    });

    test('no courses gives no plan', () {
      expect(
        planQuickSession(
          courseIds: const <int>[],
          averageByCourse: const <int, double>{},
          minutes: 2,
        ),
        isNull,
      );
    });
  });

  test('averageMastery', () {
    expect(averageMastery(const <int, double>{}), isNull);
    expect(averageMastery(<int, double>{1: 0.2, 2: 0.6}), closeTo(0.4, 1e-9));
  });

  test('the session opens a short quiz on the chosen lecture', () {
    const target = QuickSessionTarget(
      plan: QuickSessionPlan(courseId: 4, questionCount: 3),
      lectureId: 17,
    );
    expect(target.location, '/quiz/17?course=4&max=3');
  });
}
