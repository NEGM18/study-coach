import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/courses/domain/topic_detail.dart';
import 'package:study_coach/features/courses/presentation/topic_detail_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const Json _detail = <String, Object?>{
  'topic_id': 13,
  'course_id': 1,
  'name': 'Deadlocks',
  'mastery': 0.38,
  'history': <Object?>[
    {'mastery': 0.2, 'recorded_at': '2026-12-20T10:00:00Z'},
    {'mastery': 0.31, 'recorded_at': '2026-12-21T10:00:00Z'},
    {'mastery': 0.38, 'recorded_at': '2026-12-22T10:00:00Z'},
  ],
  'change': {'from': 0.2, 'to': 0.38},
  'attempts': 5,
  'correct': 3,
  'quotes': <Object?>[
    {
      'chunk_id': 'l7_c004',
      'lecture_id': 7,
      'lecture_title': 'Lecture 6',
      'text': 'A deadlock needs four conditions at the same time.',
      'start_s': 1635.0,
      'slide_no': null,
    },
  ],
};

class _Backend implements HttpClientAdapter {
  final List<String> calls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add('${options.method} ${options.uri.path}');
    return ResponseBody.fromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(_detail))),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('reads the detail, its change and quotes', () {
    final detail = TopicDetail.fromJson(_detail);
    expect(detail.topic.name, 'Deadlocks');
    expect(detail.history.map((p) => p.mastery), <double>[0.2, 0.31, 0.38]);
    expect(detail.hasChange, isTrue);
    expect(detail.quotes.single.lectureId, 7);
    final empty = TopicDetail.fromJson(const <String, Object?>{
      'topic_id': 2,
      'course_id': 1,
      'name': 'Trees',
      'history': <Object?>[
        {'mastery': 'x', 'recorded_at': 'never'},
      ],
    });
    expect(empty.mastery, isNull);
    expect(empty.history, isEmpty);
    expect(empty.hasChange, isFalse);
  });

  test('the demo topic follows the answers given this session', () {
    final store = DemoStore();
    final detail = TopicDetail.fromJson(store.topicDetail(1, 13));
    expect(detail.history.length, detail.attempts);
    expect(detail.quotes, isNotEmpty);
  });

  testWidgets('shows the change, the quotes and opens practice for it', (
    tester,
  ) async {
    final backend = _Backend();
    final router = GoRouter(
      initialLocation: '/courses/1/topics/13',
      routes: <RouteBase>[
        GoRoute(
          path: '/courses/:id/topics/:topicId',
          builder: (context, state) =>
              const TopicDetailScreen(courseId: 1, topicId: 13),
        ),
        GoRoute(
          path: '/quiz/start',
          builder: (context, state) =>
              Text('quiz ${state.uri.queryParameters['topic']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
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
      ),
    );
    await tester.pumpAndSettle();

    expect(backend.calls, <String>['GET /api/v1/courses/1/topics/13']);
    expect(find.text('Deadlocks'), findsOneWidget);
    expect(find.text('38%'), findsOneWidget);
    expect(find.text('20% → 38% in 5 tries'), findsOneWidget);
    expect(find.text('3 of 5 answers right'), findsOneWidget);
    expect(
      find.text('“A deadlock needs four conditions at the same time.”'),
      findsOneWidget,
    );
    expect(find.text('Lecture 6 · 27:15'), findsOneWidget);

    await tester.tap(find.text('Practise this topic'));
    await tester.pumpAndSettle();
    expect(find.text('quiz 13'), findsOneWidget);
  });
}
