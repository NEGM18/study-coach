import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/readiness/data/readiness_models.dart';
import 'package:study_coach/features/readiness/domain/readiness_entities.dart';
import 'package:study_coach/features/readiness/domain/readiness_repository.dart';

class ApiReadinessRepository implements ReadinessRepository {
  ApiReadinessRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<ExamReadinessEntity> fetchExamReadiness({
    required int courseId,
    required List<int> topicIds,
  }) async {
    final json = await _apiClient.getJson(
      '/courses/$courseId/readiness',
      queryParameters: <String, Object?>{'topic_ids': topicIds},
    );
    return ExamReadinessDto.fromJson(json).toEntity();
  }
}
