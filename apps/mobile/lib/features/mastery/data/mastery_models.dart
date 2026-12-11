import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:study_coach/features/mastery/domain/mastery_entities.dart';

part 'mastery_models.freezed.dart';
part 'mastery_models.g.dart';

@freezed
abstract class MasteryDto with _$MasteryDto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory MasteryDto({
    required int topicId,
    required double mastery,
    required DateTime updatedAt,
  }) = _MasteryDto;

  const MasteryDto._();

  factory MasteryDto.fromJson(Map<String, dynamic> json) =>
      _$MasteryDtoFromJson(json);

  TopicMasteryEntity toEntity() => TopicMasteryEntity(
    topicId: topicId,
    mastery: mastery,
    updatedAt: updatedAt,
  );
}
