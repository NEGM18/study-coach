/// The student's last pick on a card and when the card comes back.
class FlashcardReview {
  const new({
    required this.box,
    required this.isKnown,
    required this.dueOn,
    this.reviewCount = 1,
  });

  /// Reads the `review` object of a card row. Null for a card never reviewed
  /// or a row without a readable due day.
  static FlashcardReview? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final dueOn = DateTime.tryParse(json['due_on'] as String? ?? '');
    if (dueOn == null) {
      return null;
    }
    return FlashcardReview(
      box: (json['box'] as num?)?.toInt() ?? 1,
      isKnown: json['is_known'] == true,
      dueOn: DateTime(dueOn.year, dueOn.month, dueOn.day),
      reviewCount: (json['review_count'] as num?)?.toInt() ?? 1,
    );
  }

  /// Leitner box 1 to 5: 1 comes back tomorrow, 5 in a month.
  final int box;
  final bool isKnown;

  /// The local day the card is due again.
  final DateTime dueOn;
  final int reviewCount;
}

/// One study card the server wrote from a lecture excerpt.
class Flashcard {
  const new({
    required this.id,
    required this.front,
    required this.back,
    this.chunkId,
    this.startS,
    this.slideNo,
    this.review,
    this.isDue = false,
    this.lectureId,
    this.lectureTitle,
  });

  /// Reads one row of `GET /lectures/{id}/flashcards` or
  /// `GET /flashcards/due`. Null when the row has no front or back text.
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
      review: FlashcardReview.fromJson(row['review']),
      isDue: row['is_due'] == true,
      lectureId: (row['lecture_id'] as num?)?.toInt(),
      lectureTitle: row['lecture_title'] as String?,
    );
  }

  /// The usable cards of a response, in the server's order.
  static List<Flashcard> fromRows(List<Map<String, Object?>> rows) =>
      <Flashcard>[for (final row in rows) ?Flashcard.fromRow(row)];

  /// The order to study a deck in: cards due today first (longest overdue
  /// first), then cards never reviewed, then cards not due yet, keeping the
  /// deck's own order otherwise.
  static List<Flashcard> studyOrder(List<Flashcard> cards) {
    int rank(Flashcard card) => card.isDue
        ? 0
        : card.review == null
        ? 1
        : 2;
    final indexed = cards.indexed.toList()
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        if (byRank != 0) {
          return byRank;
        }
        final dueA = a.$2.review?.dueOn;
        final dueB = b.$2.review?.dueOn;
        if (a.$2.isDue && dueA != null && dueB != null) {
          final byDay = dueA.compareTo(dueB);
          if (byDay != 0) {
            return byDay;
          }
        }
        return a.$1.compareTo(b.$1);
      });
    return <Flashcard>[for (final (_, card) in indexed) card];
  }

  final int id;
  final String front;
  final String back;

  /// The lecture excerpt the answer comes from.
  final String? chunkId;

  /// Seconds into the recording where that excerpt starts.
  final double? startS;

  /// The slide or page of that excerpt, for slide and PDF lectures.
  final int? slideNo;

  /// The student's last pick, null for a card they haven't reviewed.
  final FlashcardReview? review;

  /// Due for review today or earlier.
  final bool isDue;

  /// Set on cards of the due deck, which mixes lectures.
  final int? lectureId;
  final String? lectureTitle;
}
