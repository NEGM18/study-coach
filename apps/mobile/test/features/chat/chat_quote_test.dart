import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';

void main() {
  test('reads a recorded quote with its start time', () {
    final quote = ChatQuote.fromRow(<String, Object?>{
      'chunk_id': 7,
      'lecture_id': 31,
      'lecture_title': 'Supervised vs unsupervised',
      'text': ' labeled data means we know the answer ',
      'start_s': 252.5,
      'end_s': 270,
      'slide_no': null,
      'has_audio': true,
    })!;

    expect(quote.lectureId, 31);
    expect(quote.text, 'labeled data means we know the answer');
    expect(quote.startS, 252.5);
    expect(quote.hasAudio, isTrue);
  });

  test('a slide quote has no audio even if the server says so', () {
    final quote = ChatQuote.fromRow(<String, Object?>{
      'lecture_id': 12,
      'lecture_title': 'RAG',
      'text': 'Retrieval first',
      'slide_no': 4,
      'has_audio': true,
    })!;

    expect(quote.slideNo, 4);
    expect(quote.hasAudio, isFalse);
  });

  test('skips entries with no lecture or no text', () {
    expect(ChatQuote.fromRow(<String, Object?>{'text': 'x'}), isNull);
    expect(
      ChatQuote.fromRow(<String, Object?>{'lecture_id': 1, 'text': '  '}),
      isNull,
    );
  });
}
