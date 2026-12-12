import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class Activity with _$Activity {
  const factory({
    required int topicId,
    required int position,
    required String action,
    required int minutes,
    required double? mastery,
  }) = _Activity;
  factory fromJson(Map<String, dynamic> json) => _$ActivityFromJson(json);
}
