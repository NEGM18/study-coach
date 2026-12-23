import 'package:study_coach/core/network/api_exception.dart';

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
    this.isVoice = false,
    this.reply,
    this.courseId,
    this.query,
    this.answer,
    this.lectureId,
    this.isGrounded = false,
    this.quotes = const <ChatQuote>[],
    this.usageLimit,
    this.isPending = false,
  });

  /// Reads a message saved on the phone by [toJson]. Null when it can't.
  static ChatMessage? fromJson(Map<String, Object?> json) {
    final id = (json['id'] as num?)?.toInt();
    final sentAt = DateTime.tryParse(json['sent_at'] as String? ?? '');
    if (id == null || sentAt == null) {
      return null;
    }
    final replyName = json['reply'] as String?;
    return ChatMessage(
      id: id,
      isUser: json['is_user'] == true,
      sentAt: sentAt,
      text: json['text'] as String? ?? '',
      isVoice: json['is_voice'] == true,
      reply: CoachReplyKind.values
          .where((kind) => kind.name == replyName)
          .firstOrNull,
      courseId: (json['course_id'] as num?)?.toInt(),
      query: json['query'] as String?,
      answer: json['answer'] as String?,
      lectureId: (json['lecture_id'] as num?)?.toInt(),
      isGrounded: json['is_grounded'] == true,
      quotes: <ChatQuote>[
        for (final row in json['quotes'] as List<Object?>? ?? <Object?>[])
          if (row is Map) ?ChatQuote.fromRow(Map<String, Object?>.from(row)),
      ],
      isPending: json['is_pending'] == true,
    );
  }

  final int id;
  final bool isUser;
  final DateTime sentAt;

  /// The user's words. Coach messages build their text from [reply].
  final String text;

  /// True when the user said [text] out loud and the server transcribed it.
  final bool isVoice;
  final CoachReplyKind? reply;

  /// The course the reply is about.
  final int? courseId;

  /// The question a [CoachReplyKind.grounded] reply answers.
  final String? query;

  /// The coach's own words for a [CoachReplyKind.grounded] reply, written by
  /// the server; null when the coach couldn't be reached.
  final String? answer;

  /// The lecture the [answer] draws on, if any.
  final int? lectureId;

  /// True when the [answer] comes from the course's lectures; false when no
  /// lecture covers the question and the coach answered on its own.
  final bool isGrounded;

  /// The teacher's own words the [answer] is based on.
  final List<ChatQuote> quotes;

  /// Set when the coach didn't answer because the student used this month's
  /// coach messages; the reply then explains the limit.
  final UsageLimit? usageLimit;

  /// A question asked without a connection: it waits on the phone and goes
  /// to the coach once the app is back online.
  final bool isPending;

  ChatMessage copyWith({bool? isPending}) => ChatMessage(
    id: id,
    isUser: isUser,
    sentAt: sentAt,
    text: text,
    isVoice: isVoice,
    reply: reply,
    courseId: courseId,
    query: query,
    answer: answer,
    lectureId: lectureId,
    isGrounded: isGrounded,
    quotes: quotes,
    usageLimit: usageLimit,
    isPending: isPending ?? this.isPending,
  );

  /// For keeping the conversation on the phone. A usage limit isn't kept:
  /// it is about that moment.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'is_user': isUser,
    'sent_at': sentAt.toIso8601String(),
    'text': text,
    'is_voice': isVoice,
    'reply': reply?.name,
    'course_id': courseId,
    'query': query,
    'answer': answer,
    'lecture_id': lectureId,
    'is_grounded': isGrounded,
    'quotes': <Map<String, Object?>>[for (final quote in quotes) quote.toRow()],
    'is_pending': isPending,
  };
}

/// A line the teacher said (or a slide showed) that backs a coach answer.
///
/// The server copies [text] and the times from the stored lecture excerpt,
/// so they are never written by the AI.
class ChatQuote {
  const new({
    required this.lectureId,
    required this.lectureTitle,
    required this.text,
    this.startS,
    this.slideNo,
    this.hasAudio = false,
  });

  /// Reads one entry of the `quotes` list in a `POST /chat` response. Null
  /// when the entry has no lecture or no text.
  static ChatQuote? fromRow(Map<String, Object?> row) {
    final lectureId = (row['lecture_id'] as num?)?.toInt();
    final text = (row['text'] as String? ?? '').trim();
    if (lectureId == null || text.isEmpty) {
      return null;
    }
    final startS = (row['start_s'] as num?)?.toDouble();
    return ChatQuote(
      lectureId: lectureId,
      lectureTitle: row['lecture_title'] as String? ?? '',
      text: text,
      startS: startS,
      slideNo: (row['slide_no'] as num?)?.toInt(),
      hasAudio: row['has_audio'] == true && startS != null,
    );
  }

  final int lectureId;
  final String lectureTitle;
  final String text;

  /// Seconds into the recording where the teacher says [text].
  final double? startS;

  /// The slide [text] is on, for slide and PDF lectures.
  final int? slideNo;

  /// True when the recording can be played from [startS].
  final bool hasAudio;

  /// The same row shape [fromRow] reads.
  Map<String, Object?> toRow() => <String, Object?>{
    'lecture_id': lectureId,
    'lecture_title': lectureTitle,
    'text': text,
    'start_s': startS,
    'slide_no': slideNo,
    'has_audio': hasAudio,
  };
}

/// Typed messages longer than this many words always go to the AI coach,
/// even when they contain a card keyword.
const int maxShortcutWords = 6;

/// Picks a reply for a typed question by keyword, in Arabic or English.
///
/// Short requests open a card with the screens' data (plan, readiness,
/// summary, quiz); anything else goes to the AI coach on the server.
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
