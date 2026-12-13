/// What the coach answers with. Each kind renders its own rich card.
enum CoachReplyKind {
  plan,
  readiness,
  weakTopics,
  summary,
  quiz,
  flashcards,
  upload,
  grounded,
}

class ChatMessage {
  const new({
    required this.id,
    required this.isUser,
    required this.sentAt,
    this.text = '',
    this.reply,
    this.courseId,
    this.query,
    this.answer,
    this.lectureId,
  });

  final int id;
  final bool isUser;
  final DateTime sentAt;

  /// The user's words. Coach messages build their text from [reply].
  final String text;
  final CoachReplyKind? reply;

  /// The course the reply is about.
  final int? courseId;

  /// The question a [CoachReplyKind.grounded] reply answers.
  final String? query;

  /// The coach's own words for a [CoachReplyKind.grounded] reply, written by
  /// the server; null when only the lecture quote is shown.
  final String? answer;

  /// The lecture the [answer] draws on, if any.
  final int? lectureId;
}

/// Typed messages longer than this many words always go to the AI coach,
/// even when they contain a card keyword.
const int maxShortcutWords = 6;

/// Picks a reply for a typed question by keyword, in Arabic or English.
///
/// The API has no chat endpoint yet, so the coach routes questions to the
/// screens' data (plan, readiness, summary, quiz) and answers anything else
/// by quoting the closest line of the lecture transcript.
CoachReplyKind detectIntent(String text) {
  final value = text.toLowerCase();
  bool has(List<String> words) => words.any(value.contains);

  if (has(<String>['خطت', 'خطة', 'خطه', 'النهارده', 'plan', 'today'])) {
    return CoachReplyKind.plan;
  }
  if (has(<String>['جاهز', 'ready', 'readiness', 'score'])) {
    return CoachReplyKind.readiness;
  }
  if (has(<String>['ضعيف', 'أضعف', 'اضعف', 'weak'])) {
    return CoachReplyKind.weakTopics;
  }
  if (has(<String>['لخص', 'لخّص', 'ملخص', 'summar'])) {
    return CoachReplyKind.summary;
  }
  if (has(<String>['امتحن', 'اختبر', 'اختبار', 'quiz', 'test me'])) {
    return CoachReplyKind.quiz;
  }
  if (has(<String>['بطاق', 'كروت', 'flashcard', 'cards'])) {
    return CoachReplyKind.flashcards;
  }
  if (has(<String>['ارفع', 'رفع', 'upload'])) {
    return CoachReplyKind.upload;
  }
  return CoachReplyKind.grounded;
}

/// Index of the line that shares the most words with [query], or -1 when
/// nothing overlaps.
int bestMatchingLine(String query, List<String> lines) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'[\s،,.?؟!]+'))
      .where((word) => word.length >= 3)
      .toSet();
  var bestIndex = -1;
  var bestScore = 0;
  for (final (index, line) in lines.indexed) {
    final lower = line.toLowerCase();
    final score = words.where(lower.contains).length;
    if (score > bestScore) {
      bestScore = score;
      bestIndex = index;
    }
  }
  return bestIndex;
}
