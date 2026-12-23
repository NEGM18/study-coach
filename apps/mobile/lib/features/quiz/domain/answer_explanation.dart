import 'package:study_coach/core/demo/demo_data.dart' show Json;

/// One explanation of a quiz answer, written in one style
/// (`step_by_step`, `analogy`, `example` or `definition`).
class ExplanationOption {
  const new({
    required this.id,
    required this.style,
    required this.text,
    this.label,
  });

  factory fromJson(Json json) => ExplanationOption(
    id: (json['explanation_id'] as num?)?.toInt() ?? 0,
    style: json['style'] is String ? json['style']! as String : '',
    text: json['text'] is String ? json['text']! as String : '',
    label: json['label'] is String ? json['label'] as String? : null,
  );

  final int id;
  final String style;
  final String text;

  /// "A" or "B" when the student is asked to pick, otherwise null.
  final String? label;
}

/// The answer of `POST /quiz-questions/{id}/explanations`: one explanation in
/// the student's preferred style, or two to choose between ("Which
/// explanation is clearer?").
class AnswerExplanation {
  const new({
    required this.questionId,
    required this.isAskingPreference,
    required this.options,
    this.lectureTitle,
    this.slideNo,
  });

  factory fromJson(Json json) {
    final source = json['source'] is Map
        ? Map<String, Object?>.from(json['source']! as Map)
        : const <String, Object?>{};
    final options = <ExplanationOption>[
      for (final row
          in json['explanations'] is List
              ? json['explanations']! as List<Object?>
              : const <Object?>[])
        if (row is Map)
          ExplanationOption.fromJson(Map<String, Object?>.from(row)),
    ].where((option) => option.id > 0 && option.text.isNotEmpty).toList();
    return AnswerExplanation(
      questionId: (json['question_id'] as num?)?.toInt() ?? 0,
      isAskingPreference: json['ask_preference'] == true && options.length == 2,
      options: options,
      lectureTitle: source['lecture_title'] is String
          ? source['lecture_title'] as String?
          : null,
      slideNo: (source['slide_no'] as num?)?.toInt(),
    );
  }

  /// Nothing to show: the server could not write an explanation.
  factory unavailable(int questionId) => AnswerExplanation(
    questionId: questionId,
    isAskingPreference: false,
    options: const <ExplanationOption>[],
  );

  final int questionId;
  final bool isAskingPreference;
  final List<ExplanationOption> options;
  final String? lectureTitle;
  final int? slideNo;

  bool get isEmpty => options.isEmpty;
}
