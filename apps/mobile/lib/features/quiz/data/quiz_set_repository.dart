import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

/// The questions of one quiz, and how many the student asked for and how
/// many exist, so the screen can say when there were fewer.
class QuizSet {
  const new({
    required this.questions,
    required this.requested,
    required this.available,
  });

  /// Parses the `GET /quiz-questions` answer.
  factory fromJson(Json json) {
    final rows = (json['questions'] as List<Object?>?) ?? const <Object?>[];
    final questions = <QuizQuestion>[
      for (final row in rows)
        if (row is Map) QuizQuestion.fromJson(Map<String, Object?>.from(row)),
    ];
    return QuizSet(
      questions: questions,
      requested: (json['requested'] as num?)?.toInt() ?? questions.length,
      available: (json['available'] as num?)?.toInt() ?? questions.length,
    );
  }

  final List<QuizQuestion> questions;
  final int requested;
  final int available;

  /// The course or topic has fewer questions than the student asked for.
  bool get isShort => questions.length < requested;
}

/// Loads a quiz. Auto-disposed, so "another quiz" draws a fresh sample.
///
/// The one-lecture route with no count keeps reading
/// `GET /lectures/{id}/questions` (every question, in order), as the watch
/// session and the lecture screen did before.
final FutureProviderFamily<QuizSet, QuizRequest> quizSetProvider =
    FutureProvider.autoDispose.family<QuizSet, QuizRequest>((
      ref,
      request,
    ) async {
      final api = ref.watch(studyCoachApiProvider);
      final lectureId = request.lectureId;
      if (request.scope == QuizScope.lecture &&
          request.count == null &&
          lectureId != null) {
        final rows = await api.getLectureQuestions(lectureId);
        final questions = rows.map(QuizQuestion.fromJson).toList();
        return QuizSet(
          questions: questions,
          requested: questions.length,
          available: questions.length,
        );
      }
      return QuizSet.fromJson(await api.getQuizQuestions(request.apiQuery));
    });
