import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:study_coach/features/readiness/domain/readiness_entities.dart';

part 'readiness_models.freezed.dart';
part 'readiness_models.g.dart';

@freezed
abstract class ExamReadinessDto with _$ExamReadinessDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory ExamReadinessDto({
    required double coverage,
    required int assessedTopicCount,
    required int topicCount,
    double? score,
  }) = _ExamReadinessDto;

  const ExamReadinessDto._();

  factory ExamReadinessDto.fromJson(Map<String, dynamic> json) =>
      _$ExamReadinessDtoFromJson(json);

  ExamReadinessEntity toEntity() => ExamReadinessEntity(
    score: score,
    coverage: coverage,
    assessedTopicCount: assessedTopicCount,
    topicCount: topicCount,
  );
}
