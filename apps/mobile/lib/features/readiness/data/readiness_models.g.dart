// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'readiness_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ExamReadinessDto _$ExamReadinessDtoFromJson(Map<String, dynamic> json) =>
    _ExamReadinessDto(
      coverage: (json['coverage'] as num).toDouble(),
      assessedTopicCount: (json['assessed_topic_count'] as num).toInt(),
      topicCount: (json['topic_count'] as num).toInt(),
      score: (json['score'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$ExamReadinessDtoToJson(_ExamReadinessDto instance) =>
    <String, dynamic>{
      'coverage': instance.coverage,
      'assessed_topic_count': instance.assessedTopicCount,
      'topic_count': instance.topicCount,
      'score': instance.score,
    };
