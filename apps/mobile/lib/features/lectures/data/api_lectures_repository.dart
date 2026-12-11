import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/lectures/data/lecture_models.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/domain/lectures_repository.dart';

class ApiLecturesRepository implements LecturesRepository {
  ApiLecturesRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<List<LectureEntity>> fetchCourseLectures(int courseId) async {
    final rows = await _apiClient.getJsonList('/courses/$courseId/lectures');
    return rows
        .map((row) => LectureDto.fromJson(row).toEntity())
        .toList(growable: false);
  }

  @override
  Future<LectureEntity> fetchLecture(int lectureId) async {
    final json = await _apiClient.getJson('/lectures/$lectureId');
    return LectureDto.fromJson(json).toEntity();
  }

  @override
  Future<List<LectureChunkEntity>> fetchLectureChunks(int lectureId) async {
    final rows = await _apiClient.getJsonList('/lectures/$lectureId/chunks');
    return rows
        .map((row) => LectureChunkDto.fromJson(row).toEntity())
        .toList(growable: false);
  }

  @override
  Future<QueuedLectureEntity> uploadLecture({
    required int courseId,
    required ResolvedLectureUpload upload,
    UploadProgressListener? onProgress,
  }) async {
    final json = await _apiClient.postBytes(
      '/lectures',
      bytes: upload.bytes,
      contentType: upload.contentType,
      queryParameters: <String, Object?>{
        'course_id': courseId,
        'title': upload.title,
        'source_type': upload.sourceType.name,
      },
      onSendProgress: onProgress,
    );
    return QueuedLectureDto.fromJson(json).toEntity();
  }
}
