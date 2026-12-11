// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'study_plan_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_StudyPlanActivityDto _$StudyPlanActivityDtoFromJson(
  Map<String, dynamic> json,
) => _StudyPlanActivityDto(
  topicId: (json['topic_id'] as num).toInt(),
  position: (json['position'] as num).toInt(),
  action: json['action'] as String,
  minutes: (json['minutes'] as num).toInt(),
  updatedAt: DateTime.parse(json['updated_at'] as String),
  mastery: (json['mastery'] as num?)?.toDouble(),
);

Map<String, dynamic> _$StudyPlanActivityDtoToJson(
  _StudyPlanActivityDto instance,
) => <String, dynamic>{
  'topic_id': instance.topicId,
  'position': instance.position,
  'action': instance.action,
  'minutes': instance.minutes,
  'updated_at': instance.updatedAt.toIso8601String(),
  'mastery': instance.mastery,
};
