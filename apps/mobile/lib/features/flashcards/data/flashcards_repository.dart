import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/flashcards/domain/flashcard.dart';

export 'package:study_coach/features/flashcards/domain/flashcard.dart';

/// Reads and makes a lecture's flashcards through [StudyCoachApi]. The server
/// writes them with the lecture's summary and quiz, and keeps the student's
/// picks so cards marked for review come back when they are due.
class FlashcardsRepository {
  const new(this._api);

  final StudyCoachApi _api;

  /// The lecture's deck in study order: due cards first.
  Future<List<Flashcard>> fetch(int lectureId) async => Flashcard.studyOrder(
    Flashcard.fromRows(await _api.getLectureFlashcards(lectureId)),
  );

  /// Has the server write cards for a finished lecture that has none yet.
  /// An empty result means the lecture teaches too little for cards.
  Future<List<Flashcard>> make(int lectureId) async =>
      Flashcard.fromRows(await _api.makeLectureFlashcards(lectureId));

  /// Saves "I know it" or "review again" on one card and returns when it
  /// comes back.
  Future<FlashcardReview?> review(int cardId, {required bool isKnown}) async {
    final answer = await _api.reviewFlashcard(cardId, isKnown: isKnown);
    return FlashcardReview.fromJson(answer['review']);
  }

  /// Every card due today or earlier, across the student's courses.
  Future<List<Flashcard>> due() async =>
      Flashcard.fromRows(await _api.getDueFlashcards());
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

/// Cards due for review today, from every lecture. Auto-disposed so the count
/// is fresh each time the plan screen or the due deck opens.
final FutureProvider<List<Flashcard>> dueFlashcardsProvider =
    FutureProvider.autoDispose<List<Flashcard>>(
      (ref) => ref.watch(flashcardsRepositoryProvider).due(),
    );
