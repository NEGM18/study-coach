import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/features/quiz/domain/quiz_progress.dart';

/// Keeps unfinished quizzes on the phone, one per quiz route, so they survive
/// leaving the screen and restarting the app.
class QuizProgressStore {
  const new();

  static const String _prefix = 'quiz.progress.';

  /// Unfinished quizzes kept longer than this are dropped.
  static const Duration keepFor = Duration(days: 14);

  static String _key(String route) => '$_prefix$route';

  /// The unfinished quiz opened by [route], if any.
  Future<QuizProgress?> load(String route, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final progress = _decode(prefs.getString(_key(route)));
    if (progress == null || _isStale(progress, now ?? DateTime.now())) {
      await prefs.remove(_key(route));
      return null;
    }
    return progress;
  }

  Future<void> save(QuizProgress progress) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(progress.route), jsonEncode(progress.toJson()));
  }

  Future<void> clear(String route) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(route));
  }

  /// Every unfinished quiz, newest first.
  Future<List<QuizProgress>> all({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final clock = now ?? DateTime.now();
    final rows = <QuizProgress>[];
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      final progress = _decode(prefs.getString(key));
      if (progress == null || _isStale(progress, clock)) {
        await prefs.remove(key);
      } else {
        rows.add(progress);
      }
    }
    rows.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return rows;
  }

  static bool _isStale(QuizProgress progress, DateTime now) =>
      now.difference(progress.savedAt) > keepFor;

  static QuizProgress? _decode(String? raw) {
    if (raw == null) {
      return null;
    }
    try {
      return QuizProgress.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }
}

final quizProgressStoreProvider = Provider<QuizProgressStore>(
  (ref) => const QuizProgressStore(),
);

/// Unfinished quizzes for the Quizzes screen; refreshed when one is saved,
/// resumed or finished.
final unfinishedQuizzesProvider = FutureProvider<List<QuizProgress>>(
  (ref) => ref.watch(quizProgressStoreProvider).all(),
);
