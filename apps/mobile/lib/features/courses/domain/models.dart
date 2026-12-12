import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class Course with _$Course {
  const factory({
    required int courseId,
    required String code,
    required String name,
    required String nameAr,
    required String description,
  }) = _Course;
  factory fromJson(Map<String, dynamic> json) => _$CourseFromJson(json);
}

@freezed
abstract class Topic with _$Topic {
  const factory({
    required int topicId,
    required String name,
    required String description,
  }) = _Topic;
  factory fromJson(Map<String, dynamic> json) => _$TopicFromJson(json);
}
