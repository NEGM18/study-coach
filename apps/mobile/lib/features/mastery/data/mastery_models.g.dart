// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mastery_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_MasteryDto _$MasteryDtoFromJson(Map<String, dynamic> json) => _MasteryDto(
  topicId: (json['topic_id'] as num).toInt(),
  mastery: (json['mastery'] as num).toDouble(),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$MasteryDtoToJson(_MasteryDto instance) =>
    <String, dynamic>{
      'topic_id': instance.topicId,
      'mastery': instance.mastery,
      'updated_at': instance.updatedAt.toIso8601String(),
    };
