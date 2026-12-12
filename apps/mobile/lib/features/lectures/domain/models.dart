import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class Lecture with _$Lecture {
  const factory({
    required int lectureId,
    required int courseId,
    required String title,
    required String sourceType,
    required String status,
    required DateTime createdAt,
  }) = _Lecture;
  factory fromJson(Map<String, dynamic> json) => _$LectureFromJson(json);
}

@freezed
abstract class Excerpt with _$Excerpt {
  const factory({
    required String chunkId,
    required String text,
    required int? topicId,
    required int? slideNo,
    required double? startS,
    required double? endS,
  }) = _Excerpt;
  factory fromJson(Map<String, dynamic> json) => _$ExcerptFromJson(json);
}

@freezed
abstract class Point with _$Point {
  const factory({required String chunkId, required String text}) = _Point;
  factory fromJson(Map<String, dynamic> json) => _$PointFromJson(json);
}

@freezed
abstract class Summary with _$Summary {
  const factory({required int lectureId, required List<Point> points}) =
      _Summary;
  factory fromJson(Map<String, dynamic> json) => _$SummaryFromJson(json);
}
