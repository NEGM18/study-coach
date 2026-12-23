/// An unfinished quiz kept on the phone, so "Save and exit" can resume from
/// the same question (App screens quiz/Lost exit sheet).
///
/// Every answer is already graded and stored on the server
/// (`POST /quiz-attempts`); this only remembers where the student was, so the
/// next question, the timer and the results screen pick up where they left.
class QuizProgress {
  const new({
    required this.lectureId,
    required this.nextIndex,
    required this.answers,
    required this.elapsed,
    required this.savedAt,
    this.courseId,
    this.maxQuestions,
    this.lectureTitle = '',
    this.questionCount = 0,
  });

  /// Null when the stored value is broken or from an unknown version.
  static QuizProgress? fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final lectureId = json['lecture_id'];
    final nextIndex = json['next_index'];
    final rawAnswers = json['answers'];
    final savedAt = DateTime.tryParse('${json['saved_at']}');
    if (lectureId is! int ||
        nextIndex is! int ||
        rawAnswers is! List<Object?> ||
        savedAt == null) {
      return null;
    }
    final answers = <SavedAnswer>[];
    for (final row in rawAnswers) {
      final answer = SavedAnswer.fromJson(row);
      if (answer == null) {
        return null;
      }
      answers.add(answer);
    }
    return QuizProgress(
      lectureId: lectureId,
      courseId: json['course_id'] as int?,
      maxQuestions: json['max_questions'] as int?,
      lectureTitle: json['lecture_title'] as String? ?? '',
      questionCount: json['question_count'] as int? ?? 0,
      nextIndex: nextIndex,
      answers: answers,
      elapsed: Duration(milliseconds: json['elapsed_ms'] as int? ?? 0),
      savedAt: savedAt,
    );
  }

  final int lectureId;
  final int? courseId;

  /// The length cap the quiz was opened with (watch sessions use 3).
  final int? maxQuestions;
  final String lectureTitle;

  /// How many questions the quiz had when it was saved.
  final int questionCount;

  /// The question to show next (0-based); equals the answers so far.
  final int nextIndex;
  final List<SavedAnswer> answers;
  final Duration elapsed;
  final DateTime savedAt;

  /// Where the quiz screen opens to continue this quiz.
  String get route {
    final query = <String>[
      if (courseId != null) 'course=$courseId',
      if (maxQuestions != null) 'max=$maxQuestions',
    ];
    return query.isEmpty
        ? '/quiz/$lectureId'
        : '/quiz/$lectureId?${query.join('&')}';
  }

  /// Whether this progress still fits the questions the screen loaded: same
  /// questions in the same places, and at least one left to answer. A lecture
  /// processed again gets new questions, so old progress no longer fits.
  bool fits(List<int> questionIds) {
    if (nextIndex != answers.length || nextIndex >= questionIds.length) {
      return false;
    }
    for (final (index, answer) in answers.indexed) {
      if (questionIds[index] != answer.questionId) {
        return false;
      }
    }
    return true;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'lecture_id': lectureId,
    'course_id': courseId,
    'max_questions': maxQuestions,
    'lecture_title': lectureTitle,
    'question_count': questionCount,
    'next_index': nextIndex,
    'answers': <Object?>[for (final answer in answers) answer.toJson()],
    'elapsed_ms': elapsed.inMilliseconds,
    'saved_at': savedAt.toUtc().toIso8601String(),
  };
}

/// One graded answer of an unfinished quiz.
class SavedAnswer {
  const new({
    required this.questionId,
    required this.selected,
    required this.isCorrect,
    this.correctIndex,
  });

  static SavedAnswer? fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final questionId = json['question_id'];
    final selected = json['selected'];
    final isCorrect = json['is_correct'];
    if (questionId is! int || selected is! int || isCorrect is! bool) {
      return null;
    }
    return SavedAnswer(
      questionId: questionId,
      selected: selected,
      isCorrect: isCorrect,
      correctIndex: json['correct_index'] as int?,
    );
  }

  final int questionId;
  final int selected;
  final bool isCorrect;
  final int? correctIndex;

  Map<String, Object?> toJson() => <String, Object?>{
    'question_id': questionId,
    'selected': selected,
    'is_correct': isCorrect,
    'correct_index': correctIndex,
  };
}
