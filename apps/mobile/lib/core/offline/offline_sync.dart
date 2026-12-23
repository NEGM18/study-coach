import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/offline/outbox.dart';

const String quizAttemptsBox = 'quiz_attempts';

/// Quiz answers given without a connection stay on the phone, in order,
/// and go to `POST /quiz-attempts` once the server can be reached again.
/// The state is how many still wait.
class OfflineSync extends Notifier<int> {
  bool _isFlushing = false;

  OutboxStore get _store => ref.read(outboxStoreProvider);

  @override
  int build() {
    ref.listen<NetworkStatus>(connectivityProvider, (previous, next) {
      if (next == NetworkStatus.online && previous != next) {
        unawaited(flush());
      }
    });
    // Answers left from an earlier session go as soon as the app starts.
    scheduleMicrotask(() => unawaited(flush()));
    return 0;
  }

  /// Keeps an answer for later. Its `attempt_order` stays as given.
  Future<void> queueQuizAttempt(Json attempt) async {
    // Only the request's own fields: the API refuses any other.
    final items = await _store.load(quizAttemptsBox)
      ..add(attempt);
    await _store.save(quizAttemptsBox, items);
    if (ref.mounted) {
      state = items.length;
    }
  }

  /// Sends what waits, oldest first; stops at the first connection problem.
  Future<void> flush() async {
    if (_isFlushing) {
      return;
    }
    _isFlushing = true;
    try {
      final items = await _store.load(quizAttemptsBox);
      var sent = 0;
      while (items.isNotEmpty) {
        try {
          await ref.read(studyCoachApiProvider).recordQuizAttempt(items.first);
          sent++;
        } on Object catch (error) {
          if (isConnectionProblem(error)) {
            break;
          }
          // The server refused it (e.g. the question was removed): it would
          // be refused every time, so drop it.
          developer.log('Dropped a saved answer: $error', name: 'offline');
        }
        items.removeAt(0);
        await _store.save(quizAttemptsBox, items);
      }
      if (!ref.mounted) {
        return;
      }
      state = items.length;
      if (sent > 0) {
        ref
          ..invalidate(readinessProvider)
          ..invalidate(masteryProvider)
          ..invalidate(studyPlanProvider)
          ..invalidate(topicProgressProvider);
      }
    } finally {
      _isFlushing = false;
    }
  }
}

final offlineSyncProvider = NotifierProvider<OfflineSync, int>(OfflineSync.new);
