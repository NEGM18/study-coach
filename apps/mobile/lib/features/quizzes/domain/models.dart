import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class Question with _$Question {
  const factory({
    required int questionId,
    required int topicId,
    required String stem,
    required List<String> choices,
  }) = _Question;
  factory fromJson(Map<String, dynamic> json) => _$QuestionFromJson(json);
}

@freezed
abstract class Grade with _$Grade {
  const factory({
    required int questionId,
    required int attemptOrder,
    required bool isCorrect,
  }) = _Grade;
  factory fromJson(Map<String, dynamic> json) => _$GradeFromJson(json);
}
