import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/offline/offline_cache.dart';
import 'package:study_coach/core/offline/offline_sync.dart';
import 'package:study_coach/core/offline/saved_lectures.dart';

import 'offline_fakes.dart';

void main() {
  late SwitchableServer server;
  late MemoryOfflineCache cache;
  late MemoryOutboxStore outbox;
  late ProviderContainer container;

  StudyCoachApi api() => container.read(studyCoachApiProvider);
  NetworkStatus network() => container.read(connectivityProvider);

  setUp(() {
    server = SwitchableServer();
    server.routes['GET /health'] = (_) => <String, Object?>{'status': 'ok'};
    server.routes['GET /lectures/7'] = (_) => <String, Object?>{
      'lecture_id': 7,
      'course_id': 1,
      'title': 'Deadlocks',
      'source_type': 'audio',
      'status': 'done',
      'created_at': '2026-12-20T10:00:00Z',
    };
    server.routes['GET /lectures/7/summary'] = (_) => <String, Object?>{
      'lecture_id': 7,
      'points': <Object?>['Four conditions'],
    };
    server.routes['POST /quiz-attempts'] = (_) => <String, Object?>{
      'is_correct': true,
    };
    cache = MemoryOfflineCache();
    outbox = MemoryOutboxStore();
    container = offlineContainer(server, cache, outbox);
    addTearDown(container.dispose);
    container
      ..listen(connectivityProvider, (_, _) {})
      ..listen(offlineSyncProvider, (_, _) {});
  });

  test('a summary read online opens again without a connection', () async {
    final online = await api().getLectureSummary(7);
    await api().getLecture(7);
    server.isOnline = false;
    final offline = await api().getLectureSummary(7);
    expect(offline, online);
    expect(network(), NetworkStatus.offline);
    // The saved lectures list offers it.
    final saved = await container.read(savedLecturesProvider.future);
    expect(saved.single.title, 'Deadlocks');
  });

  test('nothing saved and no connection is still an error', () async {
    server.isOnline = false;
    await expectLater(api().getLectureSummary(9), throwsA(isA<ApiException>()));
  });

  test('a server error is not hidden behind the saved copy', () async {
    await api().getLectureSummary(7);
    server.errors['GET /lectures/7/summary'] = 500;
    await expectLater(api().getLectureSummary(7), throwsA(isA<ApiException>()));
    // The server answered, so the app is still online.
    expect(network(), NetworkStatus.online);
  });

  test('back online when the health check answers', () async {
    server.isOnline = false;
    await expectLater(api().getCourses(), throwsA(anything));
    expect(network(), NetworkStatus.offline);
    server.isOnline = true;
    await container.read(connectivityProvider.notifier).checkNow();
    await pumpEventQueue();
    expect(network(), NetworkStatus.online);
    expect(server.calls.last, 'GET /health');
  });

  test('quiz answers wait on the phone and go in order once online', () async {
    const question = QuizQuestion(
      id: 11,
      topicId: 2,
      stem: 'Deadlock?',
      choices: <String>['Yes', 'No'],
    );
    final sent = <Object?>[];
    server.routes['POST /quiz-attempts'] = (options) {
      sent.add((options.data as Map)['question_id']);
      return <String, Object?>{'is_correct': true};
    };
    server.isOnline = false;
    final quiz = container.read(quizServiceProvider);
    final first = await quiz.submit(
      question: question,
      selectedIndex: 1,
      attemptOrder: 1,
    );
    await quiz.submit(
      question: const QuizQuestion(
        id: 12,
        topicId: 2,
        stem: 'Safe state?',
        choices: <String>['Yes', 'No'],
      ),
      selectedIndex: 0,
      attemptOrder: 2,
    );
    expect(first.isSaved, isTrue);
    expect(container.read(offlineSyncProvider), 2);
    expect(outbox.boxes[quizAttemptsBox], hasLength(2));

    server.isOnline = true;
    await container.read(connectivityProvider.notifier).checkNow();
    await pumpEventQueue();
    expect(sent, <Object?>[11, 12]);
    expect(container.read(offlineSyncProvider), 0);
    expect(outbox.boxes[quizAttemptsBox], isEmpty);
  });

  test(
    'a saved answer the server refuses is dropped, not retried forever',
    () async {
      await outbox.save(quizAttemptsBox, <Map<String, Object?>>[
        <String, Object?>{
          'question_id': 99,
          'attempt_order': 1,
          'selected_index': 0,
        },
      ]);
      server.errors['POST /quiz-attempts'] = 422;
      await container.read(offlineSyncProvider.notifier).flush();
      expect(outbox.boxes[quizAttemptsBox], isEmpty);
    },
  );

  test('cache file names round-trip every key', () {
    for (final key in <String>['summary:7', 'readiness:1:2,3', 'lectures:12']) {
      final name = FileOfflineCache.fileName(key);
      expect(name, matches(RegExp(r'^[A-Za-z0-9_.%-]+\.json$')));
      expect(FileOfflineCache.keyOf(name), key);
    }
  });
}
