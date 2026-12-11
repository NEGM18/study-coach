import 'package:flutter/foundation.dart';

@immutable
class TopicMasteryEntity {
  const TopicMasteryEntity({
    required this.topicId,
    required this.mastery,
    required this.updatedAt,
  });

  final int topicId;
  final double mastery;
  final DateTime updatedAt;

  int get masteryPercent => (mastery.clamp(0.0, 1.0) * 100).round();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TopicMasteryEntity &&
          other.topicId == topicId &&
          other.mastery == mastery &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(topicId, mastery, updatedAt);
}
