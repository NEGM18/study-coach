import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';

part 'study_plan_models.freezed.dart';
part 'study_plan_models.g.dart';

@freezed
abstract class StudyPlanActivityDto with _$StudyPlanActivityDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory StudyPlanActivityDto({
    required int topicId,
    required int position,
    required String action,
    required int minutes,
    required DateTime updatedAt,
    double? mastery,
  }) = _StudyPlanActivityDto;

  const StudyPlanActivityDto._();

  factory StudyPlanActivityDto.fromJson(Map<String, dynamic> json) =>
      _$StudyPlanActivityDtoFromJson(json);

  StudyPlanActivityEntity toEntity() => StudyPlanActivityEntity(
    topicId: topicId,
    position: position,
    action: StudyActionType.fromWire(action),
    minutes: minutes,
    mastery: mastery,
    updatedAt: updatedAt,
  );
}
