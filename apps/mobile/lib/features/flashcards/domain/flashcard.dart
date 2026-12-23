/// One study card the server wrote from a lecture excerpt.
class Flashcard {
  const new({
    required this.id,
    required this.front,
    required this.back,
    this.chunkId,
    this.startS,
    this.slideNo,
  });

  /// Reads one row of `GET /lectures/{id}/flashcards`. Null when the row has
  /// no front or back text.
  static Flashcard? fromRow(Map<String, Object?> row) {
    final front = (row['front'] as String? ?? '').trim();
    final back = (row['back'] as String? ?? '').trim();
    if (front.isEmpty || back.isEmpty) {
      return null;
    }
    return Flashcard(
      id: (row['card_id'] as num?)?.toInt() ?? 0,
      front: front,
      back: back,
      chunkId: row['chunk_id'] as String?,
      startS: (row['start_s'] as num?)?.toDouble(),
      slideNo: (row['slide_no'] as num?)?.toInt(),
    );
  }

  /// The usable cards of a response, in the server's order.
  static List<Flashcard> fromRows(List<Map<String, Object?>> rows) =>
      <Flashcard>[for (final row in rows) ?Flashcard.fromRow(row)];

  final int id;
  final String front;
  final String back;

  /// The lecture excerpt the answer comes from.
  final String? chunkId;

  /// Seconds into the recording where that excerpt starts.
  final double? startS;

  /// The slide or page of that excerpt, for slide and PDF lectures.
  final int? slideNo;
}
