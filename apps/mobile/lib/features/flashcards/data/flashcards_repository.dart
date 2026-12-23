import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/flashcards/domain/flashcard.dart';

export 'package:study_coach/features/flashcards/domain/flashcard.dart';

/// Reads and makes a lecture's flashcards through [StudyCoachApi]. The server
/// writes them with the lecture's summary and quiz.
class FlashcardsRepository {
  const new(this._api);

  final StudyCoachApi _api;

  Future<List<Flashcard>> fetch(int lectureId) async =>
      Flashcard.fromRows(await _api.getLectureFlashcards(lectureId));

  /// Has the server write cards for a finished lecture that has none yet.
  /// An empty result means the lecture teaches too little for cards.
  Future<List<Flashcard>> make(int lectureId) async =>
      Flashcard.fromRows(await _api.makeLectureFlashcards(lectureId));
}

final flashcardsRepositoryProvider = Provider<FlashcardsRepository>(
  (ref) => FlashcardsRepository(ref.watch(studyCoachApiProvider)),
);

/// Auto-disposed so reopening a lecture's cards fetches the current deck,
/// for example after it finished processing.
final FutureProviderFamily<List<Flashcard>, int> flashcardsProvider =
    FutureProvider.autoDispose.family<List<Flashcard>, int>(
      (ref, lectureId) =>
          ref.watch(flashcardsRepositoryProvider).fetch(lectureId),
    );
