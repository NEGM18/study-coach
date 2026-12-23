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
}
