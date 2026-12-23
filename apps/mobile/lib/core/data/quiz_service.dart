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
    this.explanation,
    this.source,
    this.isSaved = false,
  });

  /// Reads a `POST /quiz-attempts` response.
  factory fromJson(Json json, {int? fallbackCorrectIndex}) => AnswerResult(
    isCorrect: json['is_correct'] == true,
    correctIndex:
        (json['correct_index'] as num?)?.toInt() ?? fallbackCorrectIndex,
    explanation: switch (json['explanation']) {
      final String text when text.trim().isNotEmpty => text.trim(),
      _ => null,
    },
    source: QuizSource.fromJson(json['source']),
  );

  final bool isCorrect;

  /// Index of the right choice, sent by the server after the answer (older
  /// servers do not send it; the demo questions carry it on the device).
  final int? correctIndex;

  /// Why the right choice is right, written with the question.
  final String? explanation;

  /// The lecture part to read again.
  final QuizSource? source;

  /// True when there was no connection: the answer waits on the phone and
  /// is graded once it reaches the server, so [isCorrect] isn't known yet.
  final bool isSaved;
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
    int hintCount = 0,
  }) async {
    final attempt = <String, Object?>{
      'question_id': question.id,
      'attempt_order': attemptOrder,
      'selected_index': selectedIndex,
      if (hintCount > 0) 'hint_count': hintCount,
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
    return AnswerResult.fromJson(
      result,
      fallbackCorrectIndex: _demoCorrectIndex(question.id),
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
