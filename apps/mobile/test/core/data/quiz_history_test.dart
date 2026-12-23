import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/quiz_history.dart';
import 'package:study_coach/core/state/session_controller.dart';

void main() {
  test('reads the totals and the newest quizzes, skipping broken rows', () {
    final history = QuizHistory.fromJson(<String, Object?>{
      'quiz_count': 14,
      'question_count': 100,
      'correct_count': 71,
      'items': <Object?>[
        <String, Object?>{
          'course_id': 2,
          'title': 'Lecture 6',
          'question_count': 5,
          'correct_count': 4,
          'finished_at': '2026-12-22T10:00:00Z',
        },
        <String, Object?>{'course_id': 2},
      ],
    });
    expect(history?.totals.quizCount, 14);
    expect(history?.totals.correctCount, 71);
    expect(history?.records, hasLength(1));
    expect(history?.records.single.total, 5);
  });

  test('an empty answer (offline demo) is not a history', () {
    expect(QuizHistory.fromJson(const <String, Object?>{}), isNull);
  });

  test('server totals win over the local list for the summary', () {
    final state = SessionState.initial();
    expect(state.quizCount, state.quizHistory.length);
    final withTotals = state.copyWith(
      quizTotals: const QuizTotals(
        quizCount: 14,
        questionCount: 100,
        correctCount: 71,
      ),
    );
    expect(withTotals.quizCount, 14);
    expect(withTotals.quizAccuracy, closeTo(0.71, 1e-9));
    final none = state.copyWith(
      quizHistory: const <QuizRecord>[],
      quizTotals: const QuizTotals(
        quizCount: 0,
        questionCount: 0,
        correctCount: 0,
      ),
    );
    expect(none.quizAccuracy, 0);
  });
}
