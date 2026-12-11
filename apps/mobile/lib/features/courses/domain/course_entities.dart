import 'package:flutter/foundation.dart';

@immutable
class CourseEntity {
  const CourseEntity({
    required this.courseId,
    required this.code,
    required this.name,
    required this.nameAr,
    required this.description,
  });

  final int courseId;
  final String code;
  final String name;
  final String nameAr;
  final String description;

  String displayName(String languageCode) {
    if (languageCode == 'ar' && nameAr.trim().isNotEmpty) {
      return nameAr.trim();
    }
    return name;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseEntity &&
          other.courseId == courseId &&
          other.code == code &&
          other.name == name &&
          other.nameAr == nameAr &&
          other.description == description;

  @override
  int get hashCode => Object.hash(courseId, code, name, nameAr, description);
}

@immutable
class CourseTopicEntity {
  const CourseTopicEntity({
    required this.topicId,
    required this.courseId,
    required this.name,
    required this.description,
  });

  final int topicId;
  final int courseId;
  final String name;
  final String description;

  bool get isSyllabusTopic => name.trim().toLowerCase() != 'other';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseTopicEntity &&
          other.topicId == topicId &&
          other.courseId == courseId &&
          other.name == name &&
          other.description == description;

  @override
  int get hashCode => Object.hash(topicId, courseId, name, description);
}
