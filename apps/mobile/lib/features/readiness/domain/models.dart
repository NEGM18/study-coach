import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class Mastery with _$Mastery {
  const factory({required int topicId, required double mastery}) = _Mastery;
  factory fromJson(Map<String, dynamic> json) => _$MasteryFromJson(json);
}

@freezed
abstract class Readiness with _$Readiness {
  const factory({
    required double? score,
    required double coverage,
    required int assessedTopicCount,
    required int topicCount,
  }) = _Readiness;
  factory fromJson(Map<String, dynamic> json) => _$ReadinessFromJson(json);
}
