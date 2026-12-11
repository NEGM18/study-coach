import 'package:study_coach/features/readiness/domain/readiness_entities.dart';

abstract interface class ReadinessRepository {
  Future<ExamReadinessEntity> fetchExamReadiness({
    required int courseId,
    required List<int> topicIds,
  });
}
