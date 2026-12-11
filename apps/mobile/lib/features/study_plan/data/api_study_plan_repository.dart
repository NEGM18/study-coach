import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/study_plan/data/study_plan_models.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_repository.dart';

class ApiStudyPlanRepository implements StudyPlanRepository {
  ApiStudyPlanRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<List<StudyPlanActivityEntity>> fetchStudyPlan(int courseId) async {
    final rows = await _apiClient.getJsonList(
      '/study-plan',
      queryParameters: <String, Object?>{'course_id': courseId},
    );
    return rows
        .map((row) => StudyPlanActivityDto.fromJson(row).toEntity())
        .toList(growable: false);
  }
}
