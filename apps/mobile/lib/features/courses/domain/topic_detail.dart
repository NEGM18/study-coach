import 'package:study_coach/core/data/study_models.dart';

/// One value of a student's mastery of a topic, as Model A saved it.
class MasteryPoint {
  const new(this.mastery, this.recordedAt);

  final double mastery;
  final DateTime recordedAt;
}

/// A lecture excerpt Model C tagged with the topic.
class TopicQuote {
  const new({
    required this.chunkId,
    required this.lectureId,
    required this.lectureTitle,
    required this.text,
    this.startS,
    this.slideNo,
  });

  static TopicQuote? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final text = (json['text'] as String? ?? '').trim();
    final lectureId = (json['lecture_id'] as num?)?.toInt();
    if (text.isEmpty || lectureId == null) {
      return null;
    }
    return TopicQuote(
      chunkId: json['chunk_id'] as String? ?? '',
      lectureId: lectureId,
      lectureTitle: json['lecture_title'] as String? ?? '',
      text: text,
      startS: (json['start_s'] as num?)?.toDouble(),
      slideNo: (json['slide_no'] as num?)?.toInt(),
    );
  }

  final String chunkId;
  final int lectureId;
  final String lectureTitle;
  final String text;
  final double? startS;
  final int? slideNo;
}

/// `GET /courses/{cid}/topics/{tid}`: what the topic screen shows.
class TopicDetail {
  const new({
    required this.topic,
    required this.mastery,
    required this.history,
    required this.attempts,
    required this.correct,
    required this.quotes,
    this.changeFrom,
    this.changeTo,
  });

  factory fromJson(Map<String, Object?> json) {
    final change = json['change'];
    return TopicDetail(
      topic: Topic.fromJson(json),
      mastery: (json['mastery'] as num?)?.toDouble(),
      history: <MasteryPoint>[
        for (final row in json['history'] as List<Object?>? ?? const [])
          ?_point(row),
      ],
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      correct: (json['correct'] as num?)?.toInt() ?? 0,
      quotes: <TopicQuote>[
        for (final row in json['quotes'] as List<Object?>? ?? const [])
          ?TopicQuote.fromJson(row),
      ],
      changeFrom: change is Map ? (change['from'] as num?)?.toDouble() : null,
      changeTo: change is Map ? (change['to'] as num?)?.toDouble() : null,
    );
  }

  static MasteryPoint? _point(Object? row) {
    if (row is! Map) {
      return null;
    }
    final mastery = row['mastery'];
    final at = DateTime.tryParse(row['recorded_at'] as String? ?? '');
    if (mastery is! num || at == null) {
      return null;
    }
    return MasteryPoint(mastery.toDouble(), at);
  }

  final Topic topic;

  /// Model A's latest value, null before any try.
  final double? mastery;

  /// Recent values, oldest first.
  final List<MasteryPoint> history;
  final int attempts;
  final int correct;
  final List<TopicQuote> quotes;

  /// First and latest mastery ever, for "20 % → 38 % in 5 tries".
  final double? changeFrom;
  final double? changeTo;

  bool get hasChange => changeFrom != null && changeTo != null && attempts > 0;
}
