import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/offline/offline_sync.dart';

/// Result of one graded answer.
class AnswerResult {
  const new({
    required this.isCorrect,
    required this.correctIndex,
    this.isSaved = false,
  });

  final bool isCorrect;

  /// True when there was no connection: the answer waits on the phone and
  /// is graded once it reaches the server, so [isCorrect] isn't known yet.
  final bool isSaved;

  /// Index of the right choice when known. The real API does not send it,
  /// so it is only set for the demo questions.
  final int? correctIndex;
}

/// Sends quiz answers to `POST /quiz-attempts` and refreshes what they move:
/// mastery, readiness and the study plan of the course.
class QuizService {
  new(this._ref);

  final Ref _ref;

  Future<AnswerResult> submit({
    required QuizQuestion question,
    required int selectedIndex,
    required int attemptOrder,
  }) async {
    final attempt = <String, Object?>{
      'question_id': question.id,
      'attempt_order': attemptOrder,
      'selected_index': selectedIndex,
    };
    final Json result;
    try {
      result = await _ref
          .read(studyCoachApiProvider)
          .recordQuizAttempt(attempt);
    } on Object catch (error) {
      if (!isConnectionProblem(error)) {
        rethrow;
      }
      await _ref.read(offlineSyncProvider.notifier).queueQuizAttempt(attempt);
      return AnswerResult(
        isCorrect: false,
        correctIndex: _demoCorrectIndex(question.id),
        isSaved: true,
      );
    }
    // A question's topic may belong to another course than the screen's, so
    // refresh every course's learning state.
    _ref
      ..invalidate(readinessProvider)
      ..invalidate(masteryProvider)
      ..invalidate(studyPlanProvider)
      ..invalidate(topicProgressProvider);
    return AnswerResult(
      isCorrect: result['is_correct'] == true,
      correctIndex: _demoCorrectIndex(question.id),
    );
  }

  /// DEMO MODE: the sample questions carry their answer on the device.
  int? _demoCorrectIndex(int questionId) {
    for (final question in demoQuestions) {
      if (question.questionId == questionId) {
        return question.correctIndex;
      }
    }
    return null;
  }
}

final quizServiceProvider = Provider<QuizService>(QuizService.new);
