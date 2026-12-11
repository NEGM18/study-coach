import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/mastery/data/mastery_models.dart';
import 'package:study_coach/features/mastery/domain/mastery_entities.dart';
import 'package:study_coach/features/mastery/domain/mastery_repository.dart';

class ApiMasteryRepository implements MasteryRepository {
  ApiMasteryRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<List<TopicMasteryEntity>> fetchCourseMastery(int courseId) async {
    final rows = await _apiClient.getJsonList(
      '/mastery',
      queryParameters: <String, Object?>{'course_id': courseId},
    );
    return rows
        .map((row) => MasteryDto.fromJson(row).toEntity())
        .toList(growable: false);
  }
}
