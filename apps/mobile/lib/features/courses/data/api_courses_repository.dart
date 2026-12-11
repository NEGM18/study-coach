import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/courses/data/course_models.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';

class ApiCoursesRepository implements CoursesRepository {
  ApiCoursesRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<List<CourseEntity>> fetchCourses() async {
    final rows = await _apiClient.getJsonList('/courses');
    return rows
        .map((row) => CourseDto.fromJson(row).toEntity())
        .toList(growable: false);
  }

  @override
  Future<List<CourseTopicEntity>> fetchTopics(int courseId) async {
    final rows = await _apiClient.getJsonList('/courses/$courseId/topics');
    return rows
        .map((row) => TopicDto.fromJson(row).toEntity())
        .toList(growable: false);
  }

  @override
  Future<void> joinCourse(int courseId) async {
    final json = await _apiClient.postJson('/courses/$courseId/join');
    CourseMembershipDto.fromJson(json);
  }
}
