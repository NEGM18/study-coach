import 'package:flutter/foundation.dart';

@immutable
class ExamReadinessEntity {
  const ExamReadinessEntity({
    required this.score,
    required this.coverage,
    required this.assessedTopicCount,
    required this.topicCount,
  });

  final double? score;
  final double coverage;
  final int assessedTopicCount;
  final int topicCount;

  int? get scorePercent =>
      score == null ? null : (score!.clamp(0.0, 1.0) * 100).round();

  int get coveragePercent => (coverage.clamp(0.0, 1.0) * 100).round();
}

@immutable
class ReadinessQuery {
  ReadinessQuery({required this.courseId, required Iterable<int> topicIds})
    : topicIds = List<int>.unmodifiable(topicIds.toSet().toList()..sort());

  final int courseId;
  final List<int> topicIds;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReadinessQuery &&
          other.courseId == courseId &&
          listEquals(other.topicIds, topicIds);

  @override
  int get hashCode => Object.hash(courseId, Object.hashAll(topicIds));
}
