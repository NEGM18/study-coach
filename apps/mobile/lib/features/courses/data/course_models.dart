import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';

part 'course_models.freezed.dart';
part 'course_models.g.dart';

@freezed
abstract class CourseDto with _$CourseDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory CourseDto({
    required int courseId,
    required String code,
    required String name,
    @Default('') String nameAr,
    @Default('') String description,
  }) = _CourseDto;

  const CourseDto._();

  factory CourseDto.fromJson(Map<String, dynamic> json) =>
      _$CourseDtoFromJson(json);

  CourseEntity toEntity() => CourseEntity(
    courseId: courseId,
    code: code,
    name: name,
    nameAr: nameAr,
    description: description,
  );
}

@freezed
abstract class TopicDto with _$TopicDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory TopicDto({
    required int topicId,
    required int courseId,
    required String name,
    @Default('') String description,
  }) = _TopicDto;

  const TopicDto._();

  factory TopicDto.fromJson(Map<String, dynamic> json) =>
      _$TopicDtoFromJson(json);

  CourseTopicEntity toEntity() => CourseTopicEntity(
    topicId: topicId,
    courseId: courseId,
    name: name,
    description: description,
  );
}

@freezed
abstract class CourseMembershipDto with _$CourseMembershipDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory CourseMembershipDto({
    required int courseId,
    required String role,
  }) = _CourseMembershipDto;

  factory CourseMembershipDto.fromJson(Map<String, dynamic> json) =>
      _$CourseMembershipDtoFromJson(json);
}
