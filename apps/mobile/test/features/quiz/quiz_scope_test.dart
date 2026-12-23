import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/quiz/presentation/quiz_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The real API, answered in memory: one course with two topics.
class _Backend implements HttpClientAdapter {
  new({this.questions = _twoQuestions});

  final List<Json> questions;
  final List<Uri> calls = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options.uri);
    final path = options.uri.path.replaceFirst('/api/v1', '');
    final body = switch (path) {
      '/courses' => <Json>[
        <String, Object?>{
          'course_id': 1,
          'code': 'DS',
          'name': 'Data Structures',
          'is_member': true,
        },
      ],
      '/courses/1/topics' => <Json>[
        <String, Object?>{'topic_id': 12, 'course_id': 1, 'name': 'Trees'},
        <String, Object?>{'topic_id': 14, 'course_id': 1, 'name': 'Graphs'},
      ],
      '/lectures' => const <Json>[],
      '/mastery' => const <Json>[],
      '/quiz-questions' => <String, Object?>{
        'requested': int.tryParse(options.uri.queryParameters['count'] ?? '5'),
        'available': questions.length,
        'questions': questions,
      },
      _ => const <String, Object?>{},
    };
    return ResponseBody.fromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(body))),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  Uri get quizCall =>
      calls.lastWhere((uri) => uri.path.endsWith('/quiz-questions'));

  @override
  void close({bool force = false}) {}
}

const List<Json> _twoQuestions = <Json>[
  {
    'question_id': 1,
    'topic_id': 12,
    'stem': 'What is the height of a single node?',
    'choices': <String>['0', '1'],
  },
  {
    'question_id': 2,
    'topic_id': 12,
    'stem': 'Which traversal sorts a BST?',
    'choices': <String>['inorder', 'preorder'],
  },
];

Widget _app(_Backend backend, String location) {
  final router = GoRouter(
    initialLocation: location,
    routes: <RouteBase>[
      GoRoute(
        path: '/quiz/start',
        builder: (context, state) => const QuizStartScreen(courseId: 1),
      ),
      GoRoute(
        path: '/quiz/session',
        builder: (context, state) => QuizScreen(
          request: QuizRequest.fromQuery(state.uri.queryParameters),
        ),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      studyCoachApiProvider.overrideWithValue(
        StudyCoachApi(
          client: ApiClient(
            apiBaseUrl: 'http://10.0.2.2:8000',
            httpClientAdapter: backend,
          ),
          fallback: DemoFallback(
            mode: DemoMode.off,
            liveTimeout: const Duration(seconds: 1),
          ),
          store: DemoStore(),
        ),
      ),
    ],
    child: MaterialApp.router(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

void main() {
  testWidgets('a topic quiz asks the server for that topic and count', (
    tester,
  ) async {
    final backend = _Backend();
    const request = QuizRequest(
      scope: QuizScope.topic,
      courseId: 1,
      topicIds: <int>[12],
      count: 10,
    );
    await tester.pumpWidget(_app(backend, request.location));
    await tester.pumpAndSettle();

    expect(backend.quizCall.queryParameters, <String, String>{
      'scope': 'topic',
      'course_id': '1',
      'topic_id': '12',
      'count': '10',
    });
    expect(find.text('Quiz: Trees'), findsOneWidget);
    expect(find.text('Question 1 of 2'), findsOneWidget);
    expect(find.text('Only 2 questions on this so far'), findsOneWidget);
  });

  testWidgets('a topic with no questions says how to get some', (tester) async {
    final backend = _Backend(questions: const <Json>[]);
    await tester.pumpWidget(_app(backend, placementQuizLocation(1)));
    await tester.pumpAndSettle();

    expect(backend.quizCall.queryParameters['scope'], 'placement');
    expect(find.text('No questions here yet'), findsOneWidget);
  });

  testWidgets('the start screen sends the chosen scope and count', (
    tester,
  ) async {
    final backend = _Backend();
    await tester.pumpWidget(_app(backend, '/quiz/start'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Whole course'));
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start quiz'));
    await tester.pumpAndSettle();

    expect(backend.quizCall.queryParameters, <String, String>{
      'scope': 'course',
      'course_id': '1',
      'count': '15',
    });
    expect(find.text('Course quiz: Data Structures'), findsOneWidget);
  });

  testWidgets('the start screen quizzes the chosen topic', (tester) async {
    final backend = _Backend();
    await tester.pumpWidget(_app(backend, '/quiz/start'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Graphs'));
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start quiz'));
    await tester.pumpAndSettle();

    expect(backend.quizCall.queryParameters['topic_id'], '14');
    expect(backend.quizCall.queryParameters['count'], '10');
  });
}
