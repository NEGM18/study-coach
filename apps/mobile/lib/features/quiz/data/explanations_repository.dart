import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/quiz/domain/answer_explanation.dart';

/// Explanations of quiz answers and the student's "which is clearer?" picks
/// (`POST /quiz-questions/{id}/explanations`, `POST /explanation-preferences`).
///
/// Both calls always go to the real API: a simulated explanation would look
/// like a real one, and a pick only means something when it is stored. In
/// offline demo mode there is simply no explanation.
class ExplanationsRepository {
  new(this._api);

  final StudyCoachApi _api;

  Future<AnswerExplanation> explain(int questionId, {required String lang}) {
    final path = '/quiz-questions/$questionId/explanations';
    return _api.fallback.run(
      operation: 'POST $path',
      timeout: const Duration(seconds: 45),
      isLiveOnly: true,
      live: () async {
        final response = await _api.client.post<Map<String, dynamic>>(
          path,
          data: <String, Object?>{'lang': lang},
        );
        return AnswerExplanation.fromJson(
          Map<String, Object?>.from(response.data ?? const <String, Object?>{}),
        );
      },
      simulated: () => AnswerExplanation.unavailable(questionId),
    );
  }

  /// Stores (question, better explanation, worse explanation).
  Future<void> recordPick({
    required int questionId,
    required int chosenId,
    required int rejectedId,
  }) {
    return _api.fallback.run(
      operation: 'POST /explanation-preferences',
      isLiveOnly: true,
      live: () async {
        await _api.client.post<Map<String, dynamic>>(
          '/explanation-preferences',
          data: <String, Object?>{
            'question_id': questionId,
            'chosen_explanation_id': chosenId,
            'rejected_explanation_id': rejectedId,
          },
        );
      },
      simulated: () {},
    );
  }
}

final explanationsRepositoryProvider = Provider<ExplanationsRepository>(
  (ref) => ExplanationsRepository(ref.watch(studyCoachApiProvider)),
);

/// The explanation of one answered question, in the app's language.
final FutureProviderFamily<AnswerExplanation, (int, String)>
answerExplanationProvider =
    FutureProvider.family<AnswerExplanation, (int, String)>(
      (ref, key) => ref
          .watch(explanationsRepositoryProvider)
          .explain(key.$1, lang: key.$2),
    );
