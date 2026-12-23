import 'package:study_coach/core/data/study_models.dart';

/// An unfinished quiz kept on the phone, so "Save and exit" can resume from
/// the same question (App screens quiz/Lost exit sheet).
///
/// Every answer is already graded and stored on the server
/// (`POST /quiz-attempts`); this only remembers where the student was, so the
/// next question, the timer and the results screen pick up where they left.
class QuizProgress {
  const new({
    required this.route,
    required this.questions,
    required this.nextIndex,
    required this.answers,
    required this.elapsed,
    required this.savedAt,
    this.title = '',
  });

  /// Null when the stored value is broken or from an unknown version.
  static QuizProgress? fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final route = json['route'];
    final nextIndex = json['next_index'];
    final rawQuestions = json['questions'];
    final rawAnswers = json['answers'];
    final savedAt = DateTime.tryParse('${json['saved_at']}');
    if (route is! String ||
        route.isEmpty ||
        nextIndex is! int ||
        rawQuestions is! List<Object?> ||
        rawAnswers is! List<Object?> ||
        savedAt == null) {
      return null;
    }
    final questions = <QuizQuestion>[
      for (final row in rawQuestions)
        if (row is Map<String, Object?>) QuizQuestion.fromJson(row),
    ];
    final answers = <SavedAnswer>[];
    for (final row in rawAnswers) {
      final answer = SavedAnswer.fromJson(row);
      if (answer == null) {
        return null;
      }
      answers.add(answer);
    }
    final progress = QuizProgress(
      route: route,
      title: json['title'] as String? ?? '',
      questions: questions,
      nextIndex: nextIndex,
      answers: answers,
      elapsed: Duration(milliseconds: json['elapsed_ms'] as int? ?? 0),
      savedAt: savedAt,
    );
    return progress.isConsistent ? progress : null;
  }

  /// The app route that opens this quiz again; also its key on the phone.
  final String route;
  final String title;

  /// The quiz's own questions, kept so a sampled quiz (by topic or course)
  /// resumes with the same questions and not a new sample.
  final List<QuizQuestion> questions;

  /// The question to show next (0-based); equals the answers so far.
  final int nextIndex;
  final List<SavedAnswer> answers;
  final Duration elapsed;
  final DateTime savedAt;

  int get questionCount => questions.length;

  List<int> get questionIds => <int>[for (final q in questions) q.id];

  /// The answers belong to the first questions, in order, and at least one
  /// question is left to answer.
  bool get isConsistent {
    if (nextIndex != answers.length || nextIndex >= questions.length) {
      return false;
    }
    for (final (index, answer) in answers.indexed) {
      if (questions[index].id != answer.questionId) {
        return false;
      }
    }
    return true;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'route': route,
    'title': title,
    'questions': <Object?>[for (final q in questions) quizQuestionToJson(q)],
    'next_index': nextIndex,
    'answers': <Object?>[for (final answer in answers) answer.toJson()],
    'elapsed_ms': elapsed.inMilliseconds,
    'saved_at': savedAt.toUtc().toIso8601String(),
  };
}

/// A question as `QuizQuestion.fromJson` reads it back (no answer key).
Map<String, Object?> quizQuestionToJson(QuizQuestion question) =>
    <String, Object?>{
      'question_id': question.id,
      'topic_id': question.topicId,
      'stem': question.stem,
      'choices': question.choices,
      'answer_agreement': question.answerAgreement,
      'hint': question.hint,
      'has_source': question.hasSource,
    };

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
