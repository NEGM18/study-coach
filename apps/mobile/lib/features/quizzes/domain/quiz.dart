import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/quizzes/domain/models.dart';

class QuizController extends ChangeNotifier {
  new(this.api, this.questions);
  final ApiClient api;
  final List<Question> questions;
  final _timer = Stopwatch()..start();
  int index = 0;
  int correct = 0;
  int? selected;
  bool sending = false;
  bool? grade;
  ApiException? error;
  bool finished = false;
  Question get question => questions[index];
  bool get last => index == questions.length - 1;
  bool _alive = true;
  late Json _body;

  // The server enforces (user_id, attempt_order) across all courses, including
  // retakes. Half-second ticks since 2020 fit the signed database integer.
  static int _previous = 0;
  static int _next() {
    final now = (DateTime.now().millisecondsSinceEpoch - 1577836800000) ~/ 500;
    return _previous = math.max(now, _previous + 1);
  }

  Future<void> answer(int choice) async {
    if (selected != null || sending || finished) return;
    selected = choice;
    _body = {
      'question_id': question.questionId,
      'selected_index': choice,
      'attempt_order': _next(),
      'response_time_ms': _timer.elapsedMilliseconds.clamp(1, 2147483647),
    };
    await send();
  }

  Future<void> send() async {
    if (sending || grade != null || selected == null) return;
    sending = true;
    error = null;
    notifyListeners();
    try {
      final result = await _submit();
      if (!_alive) return;
      if (result.questionId != question.questionId ||
          result.attemptOrder != _body['attempt_order']) {
        throw const ApiException(
          kind: ApiErrorKind.unknown,
          message: 'Invalid grade',
        );
      }
      grade = result.isCorrect;
      if (result.isCorrect) correct++;
    } on ApiException catch (e) {
      error = e;
    } on Object {
      error = const ApiException(
        kind: ApiErrorKind.unknown,
        message: 'Invalid grade',
      );
    } finally {
      sending = false;
      if (_alive) notifyListeners();
    }
  }

  Future<Grade> _submit() async {
    try {
      return Grade.fromJson(await api.postJson('/quiz-attempts', _body));
    } on ApiException catch (e) {
      if (!e.network || !_alive) rethrow;
      // A lost response must not create a second record.
      return Grade.fromJson(await api.postJson('/quiz-attempts', _body));
    }
  }

  void next() {
    if (grade == null || finished) return;
    if (last) {
      finished = true;
    } else {
      index++;
      grade = null;
      selected = null;
      _timer.reset();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _alive = false;
    _timer.stop();
    super.dispose();
  }
}
