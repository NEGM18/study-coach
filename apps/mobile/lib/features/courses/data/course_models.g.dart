// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'course_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_CourseDto _$CourseDtoFromJson(Map<String, dynamic> json) => _CourseDto(
  courseId: (json['course_id'] as num).toInt(),
  code: json['code'] as String,
  name: json['name'] as String,
  nameAr: json['name_ar'] as String? ?? '',
  description: json['description'] as String? ?? '',
);

Map<String, dynamic> _$CourseDtoToJson(_CourseDto instance) =>
    <String, dynamic>{
      'course_id': instance.courseId,
      'code': instance.code,
      'name': instance.name,
      'name_ar': instance.nameAr,
      'description': instance.description,
    };

_TopicDto _$TopicDtoFromJson(Map<String, dynamic> json) => _TopicDto(
  topicId: (json['topic_id'] as num).toInt(),
  courseId: (json['course_id'] as num).toInt(),
  name: json['name'] as String,
  description: json['description'] as String? ?? '',
);

Map<String, dynamic> _$TopicDtoToJson(_TopicDto instance) => <String, dynamic>{
  'topic_id': instance.topicId,
  'course_id': instance.courseId,
  'name': instance.name,
  'description': instance.description,
};

_CourseMembershipDto _$CourseMembershipDtoFromJson(Map<String, dynamic> json) =>
    _CourseMembershipDto(
      courseId: (json['course_id'] as num).toInt(),
      role: json['role'] as String,
    );

Map<String, dynamic> _$CourseMembershipDtoToJson(
  _CourseMembershipDto instance,
) => <String, dynamic>{'course_id': instance.courseId, 'role': instance.role};
