import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_store.dart';

/// The Study Coach API (`/api/v1`) answered in memory, for the end-to-end
/// journey test. Requests travel through the app's real ApiClient and
/// Dio, so routes, query parameters, bodies and JSON parsing are exercised;
/// the answers come from [DemoStore], the same sample backend the demo mode
/// uses, so a quiz really changes mastery and the plan, and an upload really
/// moves from pending to processing to done as the clock advances.
class FakeBackend implements HttpClientAdapter {
  new({required DateTime Function() clock}) : store = DemoStore(clock: clock);

  final DemoStore store;

  /// Every request as "METHOD /path", in order.
  final List<String> calls = <String>[];

  /// Uploaded lecture bodies (their size in bytes) and query, by title.
  final Map<String, int> uploadedBytes = <String, int>{};
  final Map<String, Map<String, String>> uploadedQueries =
      <String, Map<String, String>>{};

  /// Bodies of `POST /quiz-attempts`, in order.
  final List<Json> attempts = <Json>[];

  /// Requests no route answered; the test fails if any appear.
  final List<String> unknown = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path.replaceFirst(RegExp('^.*/api/v1'), '');
    final method = options.method.toUpperCase();
    calls.add('$method $path');
    var size = 0;
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        size += chunk.length;
      }
    }
    try {
      final (status, body) = _route(method, path, options, size);
      return _json(body, status);
    } on Object catch (error) {
      return _json(<String, Object?>{'detail': '$error'}, 500);
    }
  }

  (int, Object?) _route(
    String method,
    String path,
    RequestOptions options,
    int bodySize,
  ) {
    final query = options.uri.queryParameters;
    final data = options.data;
    final body = data is Map
        ? Map<String, Object?>.from(data)
        : const <String, Object?>{};
    int id(int group, RegExpMatch m) => int.parse(m.group(group)!);
    RegExpMatch? match(String pattern) =>
        RegExp('^$pattern\$').firstMatch(path);
    RegExpMatch? m;

    switch (method) {
      case 'GET':
        if (path == '/courses') return (200, store.courses());
        if ((m = match(r'/courses/(\d+)/topics')) != null) {
          return (200, store.topics(id(1, m!)));
        }
        if ((m = match(r'/courses/(\d+)/readiness')) != null) {
          final topics =
              options.uri.queryParametersAll['topic_ids'] ?? <String>[];
          return (
            200,
            store.readiness(id(1, m!), <int>[
              for (final t in topics) ?int.tryParse(t),
            ]),
          );
        }
        if (path == '/lectures') {
          return (200, store.lectures(int.parse(query['course_id']!)));
        }
        if ((m = match(r'/lectures/(\d+)')) != null) {
          return (200, store.lecture(id(1, m!)));
        }
        if ((m = match(r'/lectures/(\d+)/summary')) != null) {
          return (200, store.summary(id(1, m!)));
        }
        if ((m = match(r'/lectures/(\d+)/chunks')) != null) {
          return (200, store.transcript(id(1, m!)));
        }
        if ((m = match(r'/lectures/(\d+)/audio')) != null) {
          return (200, <String, Object?>{'lecture_id': id(1, m!), 'url': null});
        }
        if ((m = match(r'/lectures/(\d+)/questions')) != null) {
          return (200, store.questions(id(1, m!)));
        }
        if ((m = match(r'/lectures/(\d+)/flashcards')) != null) {
          return (200, store.flashcards(id(1, m!)));
        }
        if (path == '/quiz-questions') {
          return (200, store.quizQuestions(Map<String, dynamic>.from(query)));
        }
        if (path == '/flashcards/due') return (200, store.dueFlashcards());
        if (path == '/mastery') {
          return (200, store.mastery(int.parse(query['course_id']!)));
        }
        if (path == '/study-plan') {
          return (200, store.studyPlan(int.parse(query['course_id']!)));
        }
        if (path == '/study-plan/week') {
          return (
            200,
            store.weekPlan(
              courseIds: <int>[
                for (final c in store.courses()) c['course_id']! as int,
              ],
              examDates: const <int, DateTime>{},
              dailyMinutes: 60,
            ),
          );
        }
        if (path == '/notifications') return (200, store.notifications());
        if (path == '/usage' || path == '/me') {
          return (200, <String, Object?>{});
        }
      case 'POST':
        if ((m = match(r'/courses/(\d+)/join')) != null) {
          return (
            200,
            <String, Object?>{'course_id': id(1, m!), 'role': 'student'},
          );
        }
        // An API without resumable uploads: the app sends the whole file.
        if (path == '/lectures/uploads') {
          return (404, <String, Object?>{'detail': 'Not Found'});
        }
        if (path == '/lectures') {
          final title = query['title'] ?? '';
          uploadedBytes[title] = bodySize;
          uploadedQueries[title] = Map<String, String>.from(query);
          return (
            202,
            store.enqueueLecture(
              courseId: int.parse(query['course_id']!),
              title: title,
              sourceType: query['source_type'] ?? '',
            ),
          );
        }
        if (path == '/quiz-attempts') {
          attempts.add(body);
          return (200, store.recordAttempt(body));
        }
        if ((m = match(r'/quiz-questions/(\d+)/explanations')) != null) {
          return (
            200,
            <String, Object?>{
              'question_id': id(1, m!),
              'explanations': <Json>[
                <String, Object?>{
                  'explanation_id': 1,
                  'style': 'plain',
                  'text': 'The answer follows from the lecture.',
                },
              ],
              'ask_preference': false,
            },
          );
        }
        if (path == '/chat') {
          return (
            200,
            <String, Object?>{'answer': 'A deadlock needs four conditions.'},
          );
        }
        if (path == '/study-sessions' || path == '/notifications/read') {
          return (200, <String, Object?>{});
        }
      case 'PUT' || 'PATCH' || 'DELETE':
        return (200, <String, Object?>{});
    }
    unknown.add('$method $path');
    return (404, <String, Object?>{'detail': 'Not Found'});
  }

  ResponseBody _json(Object? body, int status) => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}
