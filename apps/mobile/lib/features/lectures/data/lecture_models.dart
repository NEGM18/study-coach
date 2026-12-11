import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';

part 'lecture_models.freezed.dart';
part 'lecture_models.g.dart';

@freezed
abstract class LectureDto with _$LectureDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory LectureDto({
    required int lectureId,
    required int courseId,
    required String title,
    required String sourceType,
    required String status,
    required DateTime createdAt,
  }) = _LectureDto;

  const LectureDto._();

  factory LectureDto.fromJson(Map<String, dynamic> json) =>
      _$LectureDtoFromJson(json);

  LectureEntity toEntity() => LectureEntity(
    lectureId: lectureId,
    courseId: courseId,
    title: title,
    sourceType: LectureSourceType.fromWire(sourceType),
    status: LectureStatus.fromWire(status),
    createdAt: createdAt,
  );
}

@freezed
abstract class QueuedLectureDto with _$QueuedLectureDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory QueuedLectureDto({
    required int lectureId,
    required int jobId,
    required String status,
  }) = _QueuedLectureDto;

  const QueuedLectureDto._();

  factory QueuedLectureDto.fromJson(Map<String, dynamic> json) =>
      _$QueuedLectureDtoFromJson(json);

  QueuedLectureEntity toEntity() => QueuedLectureEntity(
    lectureId: lectureId,
    jobId: jobId,
    status: LectureStatus.fromWire(status),
  );
}

@freezed
abstract class LectureChunkDto with _$LectureChunkDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory LectureChunkDto({
    required String chunkId,
    required int courseId,
    required int lectureId,
    required String text,
    @Default('ar') String lang,
    int? slideNo,
    int? topicId,
    double? topicConfidence,
    double? startS,
    double? endS,
  }) = _LectureChunkDto;

  const LectureChunkDto._();

  factory LectureChunkDto.fromJson(Map<String, dynamic> json) =>
      _$LectureChunkDtoFromJson(json);

  LectureChunkEntity toEntity() => LectureChunkEntity(
    chunkId: chunkId,
    courseId: courseId,
    lectureId: lectureId,
    text: text,
    lang: lang,
    slideNo: slideNo,
    topicId: topicId,
    topicConfidence: topicConfidence,
    startS: startS,
    endS: endS,
  );
}
