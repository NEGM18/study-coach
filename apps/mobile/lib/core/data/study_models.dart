import 'package:study_coach/core/network/study_coach_api.dart';

/// Typed views over the `/api/v1` JSON (snake_case on the wire).
///
/// Hand-written for the review build; they read the same fields the API's
/// pydantic schemas send, so a later freezed version can drop in behind them.

String? _string(Object? value) => value is String ? value : null;

double? _double(Object? value) => value is num ? value.toDouble() : null;

int _int(Object? value) => value is num ? value.toInt() : 0;

class Course {
  const new({
    required this.id,
    required this.code,
    required this.name,
    this.nameAr,
    this.isMember = false,
  });

  factory fromJson(Json json) => Course(
    id: _int(json['course_id']),
    code: _string(json['code']) ?? '',
    name: _string(json['name']) ?? '',
    nameAr: _string(json['name_ar']),
    isMember: json['is_member'] == true,
  );

  final int id;
  final String code;
  final String name;
  final String? nameAr;

  /// Whether the signed-in student has joined this course on the server.
  final bool isMember;

  String displayName({required bool isArabic}) =>
      isArabic ? (nameAr ?? name) : name;
}

class Topic {
  const new({
    required this.id,
    required this.courseId,
    required this.name,
    this.nameAr,
  });

  factory fromJson(Json json) => Topic(
    id: _int(json['topic_id']),
    courseId: _int(json['course_id']),
    name: _string(json['name']) ?? '',
    nameAr: _string(json['name_ar']),
  );

  final int id;
  final int courseId;
  final String name;
  final String? nameAr;

  String displayName({required bool isArabic}) =>
      isArabic ? (nameAr ?? name) : name;
}

enum LectureStatus { pending, processing, done, failed }

/// Where the server is in processing a lecture (`stage` from the API).
enum LectureStage { queued, reading, topics, summary, done, failed }

enum SourceType { audio, slides, pdf }

class Lecture {
  const new({
    required this.id,
    required this.courseId,
    required this.title,
    required this.sourceType,
    required this.status,
    required this.createdAt,
    this.titleAr,
    this.stage,
    this.progress,
    this.stageProgress,
    this.durationSeconds,
    this.isFallback = false,
    this.isSharedByClassmate = false,
  });

  factory fromJson(Json json) => Lecture(
    id: _int(json['lecture_id']),
    courseId: _int(json['course_id']),
    title: _string(json['title']) ?? '',
    titleAr: _string(json['title_ar']),
    sourceType: SourceType.values.firstWhere(
      (type) => type.name == json['source_type'],
      orElse: () => SourceType.pdf,
    ),
    status: LectureStatus.values.firstWhere(
      (status) => status.name == json['status'],
      orElse: () => LectureStatus.pending,
    ),
    createdAt:
        DateTime.tryParse(_string(json['created_at']) ?? '')?.toLocal() ??
        DateTime.now(),
    stage: LectureStage.values
        .where((stage) => stage.name == json['stage'])
        .firstOrNull,
    progress: _double(json['progress']),
    stageProgress: _double(json['stage_progress']),
    durationSeconds: _double(json['duration_s']),
    isFallback: json['is_fallback'] == true,
    isSharedByClassmate: json['shared_by_classmate'] == true,
  );

  final int id;
  final int courseId;
  final String title;
  final String? titleAr;
  final SourceType sourceType;
  final LectureStatus status;
  final DateTime createdAt;

  /// Server-side stage; null from older APIs and simulated data.
  final LectureStage? stage;

  /// Overall progress in [0, 1], when the API reports it.
  final double? progress;

  /// Progress inside the current stage (audio transcription), in [0, 1].
  final double? stageProgress;
  final double? durationSeconds;

  /// True when part of the content is stand-in text because AI processing
  /// failed.
  final bool isFallback;

  /// True when a classmate uploaded it: its transcript, summary, quiz and
  /// cards are shared with the class (processed once). Progress stays per
  /// student.
  final bool isSharedByClassmate;

  /// [stage], or a best guess from [status] when the API sends none.
  LectureStage get effectiveStage =>
      stage ??
      switch (status) {
        LectureStatus.pending => LectureStage.queued,
        LectureStatus.processing => LectureStage.reading,
        LectureStatus.done => LectureStage.done,
        LectureStatus.failed => LectureStage.failed,
      };

  String displayTitle({required bool isArabic}) =>
      isArabic ? (titleAr ?? title) : title;
}

/// Course readiness. [score] is null when no topic is assessed yet.
class Readiness {
  const new({
    required this.score,
    required this.coverage,
    required this.assessedTopicCount,
    required this.topicCount,
  });

  factory fromJson(Json json) => Readiness(
    score: _double(json['score']),
    coverage: _double(json['coverage']) ?? 0,
    assessedTopicCount: _int(json['assessed_topic_count']),
    topicCount: _int(json['topic_count']),
  );

  final double? score;
  final double coverage;
  final int assessedTopicCount;
  final int topicCount;

  bool get hasScore => score != null;
}

enum PlanAction { assess, practice, review }

class PlanItem {
  const new({
    required this.topicId,
    required this.position,
    required this.action,
    required this.minutes,
    required this.mastery,
  });

  factory fromJson(Json json) => PlanItem(
    topicId: _int(json['topic_id']),
    position: _int(json['position']),
    action: PlanAction.values.firstWhere(
      (action) => action.name == json['action'],
      orElse: () => PlanAction.practice,
    ),
    minutes: _int(json['minutes']),
    mastery: _double(json['mastery']),
  );

  final int topicId;
  final int position;
  final PlanAction action;
  final int minutes;
  final double? mastery;
}

class TopicMastery {
  const new({required this.topicId, required this.mastery});

  factory fromJson(Json json) => TopicMastery(
    topicId: _int(json['topic_id']),
    mastery: _double(json['mastery']) ?? 0,
  );

  final int topicId;
  final double mastery;
}

class SummaryPoint {
  const new({required this.chunkId, required this.text});

  factory fromJson(Json json) => SummaryPoint(
    chunkId: _string(json['chunk_id']) ?? '',
    text: _string(json['text']) ?? '',
  );

  final String chunkId;
  final String text;
}

/// One excerpt of a lecture (`GET /lectures/{id}/chunks`): a stretch of the
/// recording, or one slide or page, with the syllabus topic Model C gave it.
class TranscriptSegment {
  const new({
    required this.start,
    required this.end,
    required this.text,
    this.chunkId,
    this.topicId,
    this.slideNo,
  });

  factory fromJson(Json json) => TranscriptSegment(
    start: _double(json['start_s']) ?? 0,
    end: _double(json['end_s']) ?? 0,
    text: _string(json['text']) ?? '',
    chunkId: _string(json['chunk_id']),
    topicId: (json['topic_id'] as num?)?.toInt(),
    slideNo: (json['slide_no'] as num?)?.toInt(),
  );

  final double start;
  final double end;
  final String text;
  final String? chunkId;

  /// Null until Model C has tagged the excerpt.
  final int? topicId;

  /// Set for slides and PDF pages; recordings have times instead.
  final int? slideNo;
}

class QuizQuestion {
  const new({
    required this.id,
    required this.topicId,
    required this.stem,
    required this.choices,
    this.answerAgreement,
    this.hint,
    this.hasSource = false,
  });

  factory fromJson(Json json) => QuizQuestion(
    id: _int(json['question_id']),
    topicId: _int(json['topic_id']),
    stem: _string(json['stem']) ?? '',
    choices: <String>[
      for (final choice in (json['choices'] as List<Object?>?) ?? <Object?>[])
        '$choice',
    ],
    answerAgreement: _double(json['answer_agreement']),
    hint: _nonBlank(json['hint']),
    hasSource: json['has_source'] == true,
  );

  final int id;
  final int topicId;
  final String stem;
  final List<String> choices;

  /// Share of the self-consistency samples that chose the stored answer
  /// (0..1); null when the question was not checked.
  final double? answerAgreement;

  /// A nudge written with the question that does not give the answer away;
  /// null for questions written before hints existed.
  final String? hint;

  /// Whether the server knows the lecture part this question comes from. The
  /// part itself ([QuizSource]) is sent only after the answer.
  final bool hasSource;

  AnswerCheck get answerCheck => answerCheckFor(answerAgreement);
}

String? _nonBlank(Object? value) {
  final text = _string(value)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// The lecture part a quiz question comes from, sent with the graded answer:
/// "read this part, Lecture 6 · 27:15" (or the slide number for slides).
class QuizSource {
  const new({
    required this.lectureId,
    required this.lectureTitle,
    required this.text,
    this.startS,
    this.slideNo,
    this.hasAudio = false,
  });

  /// Null when the row has no lecture.
  static QuizSource? fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final lectureId = json['lecture_id'];
    if (lectureId is! num) {
      return null;
    }
    final startS = _double(json['start_s']);
    return QuizSource(
      lectureId: lectureId.toInt(),
      lectureTitle: _string(json['lecture_title']) ?? '',
      text: _string(json['text']) ?? '',
      startS: startS,
      slideNo: (json['slide_no'] as num?)?.toInt(),
      hasAudio: json['has_audio'] == true && startS != null,
    );
  }

  final int lectureId;
  final String lectureTitle;

  /// A short quote of the excerpt.
  final String text;

  /// Seconds into the recording, for audio lectures.
  final double? startS;

  /// Slide number, for slide lectures.
  final int? slideNo;
  final bool hasAudio;

  /// Where the lecture screen opens: at the time for a recording.
  String get route {
    final start = startS;
    return start == null
        ? '/lectures/$lectureId'
        : '/lectures/$lectureId?t=${start.toStringAsFixed(1)}';
  }
}

/// How sure the server is of a question's answer key.
enum AnswerCheck { unchecked, agreed, mostlyAgreed }

/// Every sample agreed (1.0) -> agreed; a passing majority -> mostlyAgreed.
AnswerCheck answerCheckFor(double? agreement) {
  if (agreement == null) return AnswerCheck.unchecked;
  return agreement >= 0.999 ? AnswerCheck.agreed : AnswerCheck.mostlyAgreed;
}

/// `mm:ss` for a time in seconds.
String formatClock(double seconds) {
  final total = seconds.round();
  final minutes = (total ~/ 60).toString().padLeft(2, '0');
  final rest = (total % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}
