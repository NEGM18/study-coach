import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/features/flashcards/domain/flashcard.dart';

void main() {
  test('reads a card row with the time and slide of its source', () {
    final cards = Flashcard.fromRows(const <Map<String, Object?>>[
      {
        'card_id': 4,
        'position': 1,
        'front': '  يعني إيه TLB؟ ',
        'back': 'cache لل page table',
        'chunk_id': 'l3_c002',
        'topic_id': 12,
        'start_s': 31,
        'slide_no': null,
      },
      {'card_id': 5, 'front': 'No answer', 'back': '  '},
      {'card_id': 6, 'front': 'Slide card', 'back': 'Yes', 'slide_no': 3},
    ]);

    expect(cards.map((c) => c.id), <int>[4, 6]);
    expect(cards.first.front, 'يعني إيه TLB؟');
    expect(cards.first.startS, 31.0);
    expect(cards.first.chunkId, 'l3_c002');
    expect(cards.last.slideNo, 3);
    expect(cards.last.startS, isNull);
  });

  test('the demo deck reads as cards', () {
    final cards = Flashcard.fromRows(DemoStore().flashcards(101));
    expect(cards, hasLength(7));
    expect(cards.every((c) => c.startS != null), isTrue);
  });

  test('reads the review and due flag, null review for a new card', () {
    final card = Flashcard.fromRow(const <String, Object?>{
      'card_id': 4,
      'front': 'Q',
      'back': 'A',
      'review': <String, Object?>{
        'box': 3,
        'is_known': true,
        'due_on': '2026-12-30',
        'review_count': 2,
      },
      'is_due': false,
      'lecture_id': 9,
      'lecture_title': 'Deadlocks',
    })!;
    expect(card.review!.box, 3);
    expect(card.review!.dueOn, DateTime(2026, 12, 30));
    expect(card.lectureTitle, 'Deadlocks');
    final fresh = Flashcard.fromRow(const <String, Object?>{
      'card_id': 5,
      'front': 'Q',
      'back': 'A',
    })!;
    expect(fresh.review, isNull);
    expect(fresh.isDue, isFalse);
  });

  test('study order: due cards first, then new ones, then the rest', () {
    Flashcard card(int id, {String? due, bool isDue = false}) => Flashcard(
      id: id,
      front: 'Q$id',
      back: 'A$id',
      isDue: isDue,
      review: due == null
          ? null
          : FlashcardReview(box: 1, isKnown: false, dueOn: DateTime.parse(due)),
    );
    final ordered = Flashcard.studyOrder(<Flashcard>[
      card(1, due: '2026-12-30'),
      card(2),
      card(3, due: '2026-12-23', isDue: true),
      card(4, due: '2026-12-20', isDue: true),
      card(5),
    ]);
    expect(ordered.map((c) => c.id), <int>[4, 3, 2, 5, 1]);
  });

  test('demo picks come back the next day and show as due then', () {
    var now = DateTime(2026, 12, 23, 20);
    final store = DemoStore(clock: () => now);
    final saved = store.reviewFlashcard(1, isKnown: false);
    expect((saved['review']! as Map)['due_on'], '2026-12-24');
    expect(store.dueFlashcards(), isEmpty);
    now = DateTime(2026, 12, 24, 9);
    final due = Flashcard.fromRows(store.dueFlashcards());
    expect(due.map((c) => c.id), <int>[1]);
    expect(due.single.lectureTitle, isNotNull);
    store.reviewFlashcard(1, isKnown: true);
    expect(store.dueFlashcards(), isEmpty);
  });
}
