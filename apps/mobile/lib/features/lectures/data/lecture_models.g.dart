// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lecture_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_LectureDto _$LectureDtoFromJson(Map<String, dynamic> json) => _LectureDto(
  lectureId: (json['lecture_id'] as num).toInt(),
  courseId: (json['course_id'] as num).toInt(),
  title: json['title'] as String,
  sourceType: json['source_type'] as String,
  status: json['status'] as String,
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$LectureDtoToJson(_LectureDto instance) =>
    <String, dynamic>{
      'lecture_id': instance.lectureId,
      'course_id': instance.courseId,
      'title': instance.title,
      'source_type': instance.sourceType,
      'status': instance.status,
      'created_at': instance.createdAt.toIso8601String(),
    };

_QueuedLectureDto _$QueuedLectureDtoFromJson(Map<String, dynamic> json) =>
    _QueuedLectureDto(
      lectureId: (json['lecture_id'] as num).toInt(),
      jobId: (json['job_id'] as num).toInt(),
      status: json['status'] as String,
    );

Map<String, dynamic> _$QueuedLectureDtoToJson(_QueuedLectureDto instance) =>
    <String, dynamic>{
      'lecture_id': instance.lectureId,
      'job_id': instance.jobId,
      'status': instance.status,
    };

_LectureChunkDto _$LectureChunkDtoFromJson(Map<String, dynamic> json) =>
    _LectureChunkDto(
      chunkId: json['chunk_id'] as String,
      courseId: (json['course_id'] as num).toInt(),
      lectureId: (json['lecture_id'] as num).toInt(),
      text: json['text'] as String,
      lang: json['lang'] as String? ?? 'ar',
      slideNo: (json['slide_no'] as num?)?.toInt(),
      topicId: (json['topic_id'] as num?)?.toInt(),
      topicConfidence: (json['topic_confidence'] as num?)?.toDouble(),
      startS: (json['start_s'] as num?)?.toDouble(),
      endS: (json['end_s'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$LectureChunkDtoToJson(_LectureChunkDto instance) =>
    <String, dynamic>{
      'chunk_id': instance.chunkId,
      'course_id': instance.courseId,
      'lecture_id': instance.lectureId,
      'text': instance.text,
      'lang': instance.lang,
      'slide_no': instance.slideNo,
      'topic_id': instance.topicId,
      'topic_confidence': instance.topicConfidence,
      'start_s': instance.startS,
      'end_s': instance.endS,
    };
