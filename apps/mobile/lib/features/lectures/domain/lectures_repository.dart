import 'package:study_coach/features/lectures/domain/lecture_entities.dart';

typedef UploadProgressListener = void Function(int sentBytes, int totalBytes);

abstract interface class LecturesRepository {
  Future<List<LectureEntity>> fetchCourseLectures(int courseId);

  Future<LectureEntity> fetchLecture(int lectureId);

  Future<List<LectureChunkEntity>> fetchLectureChunks(int lectureId);

  Future<QueuedLectureEntity> uploadLecture({
    required int courseId,
    required ResolvedLectureUpload upload,
    UploadProgressListener? onProgress,
  });
}
