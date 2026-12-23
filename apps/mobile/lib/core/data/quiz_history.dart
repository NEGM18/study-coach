import 'package:study_coach/core/state/session_controller.dart';

/// Reads `GET /quiz-results` (and the totals in `POST /quiz-results`): the
/// summary over every finished quiz and the newest quizzes.
class QuizHistory {
  const new({required this.totals, required this.records});

  /// Null when [json] is not a quiz history.
  static QuizHistory? fromJson(Map<String, Object?> json) {
    final quizCount = json['quiz_count'];
    final questionCount = json['question_count'];
    final correctCount = json['correct_count'];
    if (quizCount is! num || questionCount is! num || correctCount is! num) {
      return null;
    }
    final records = <QuizRecord>[];
    for (final row in (json['items'] as List<Object?>?) ?? const <Object?>[]) {
      final record = _record(row);
      if (record != null) {
        records.add(record);
      }
    }
    return QuizHistory(
      totals: QuizTotals(
        quizCount: quizCount.toInt(),
        questionCount: questionCount.toInt(),
        correctCount: correctCount.toInt(),
      ),
      records: records,
    );
  }

  final QuizTotals totals;
  final List<QuizRecord> records;

  static QuizRecord? _record(Object? row) {
    if (row is! Map<String, Object?>) {
      return null;
    }
    final courseId = row['course_id'];
    final total = row['question_count'];
    final correct = row['correct_count'];
    final finishedAt = DateTime.tryParse('${row['finished_at']}');
    if (courseId is! num ||
        total is! num ||
        correct is! num ||
        finishedAt == null) {
      return null;
    }
    return QuizRecord(
      courseId: courseId.toInt(),
      title: row['title'] as String? ?? '',
      correct: correct.toInt(),
      total: total.toInt(),
      finishedAt: finishedAt.toLocal(),
    );
  }
}
