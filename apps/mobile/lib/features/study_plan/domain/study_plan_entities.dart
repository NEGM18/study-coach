import 'package:flutter/foundation.dart';

enum StudyActionType {
  assess,
  practice,
  review;

  static StudyActionType fromWire(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'assess' => StudyActionType.assess,
      'practice' => StudyActionType.practice,
      'review' => StudyActionType.review,
      _ => StudyActionType.assess,
    };
  }
}

@immutable
class StudyPlanActivityEntity {
  const StudyPlanActivityEntity({
    required this.topicId,
    required this.position,
    required this.action,
    required this.minutes,
    required this.updatedAt,
    this.mastery,
  });

  final int topicId;
  final int position;
  final StudyActionType action;
  final int minutes;
  final double? mastery;
  final DateTime updatedAt;

  int? get masteryPercent =>
      mastery == null ? null : (mastery!.clamp(0.0, 1.0) * 100).round();
}
