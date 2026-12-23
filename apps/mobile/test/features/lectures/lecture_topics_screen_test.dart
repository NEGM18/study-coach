import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const int _lectureId = 7;

const List<Json> _topics = <Json>[
  {'topic_id': 21, 'course_id': 2, 'name': 'Deadlocks'},
  {'topic_id': 22, 'course_id': 2, 'name': 'Semaphores'},
];

/// `GET /lectures/7/chunks` as the API returns it after Model C has run.
List<Json> _chunks({required bool spoken}) => <Json>[
  for (final (index, (topicId, text)) in <(int?, String)>[
    (21, 'A deadlock needs four conditions.'),
    (22, 'A semaphore counts free resources.'),
    (21, 'Break one condition to prevent deadlock.'),
    (null, 'Questions from last week.'),
  ].indexed)
    <String, Object?>{
      'chunk_id': spoken ? 'l7_a${index + 1}' : 'l7_s00${index + 1}',
      'text': text,
      'topic_id': topicId,
      'start_s': spoken ? 760.0 + index * 30 : null,
      'end_s': spoken ? 790.0 + index * 30 : null,
      'slide_no': spoken ? null : index + 3,
    },
];

/// The real API, answered in memory.
class _Backend implements HttpClientAdapter {
  new({required this.sourceType});

  final String sourceType;

  bool get isSpoken => sourceType == 'audio';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    final Object body;
    if (path.endsWith('/lectures/$_lectureId')) {
      body = <String, Object?>{
        'lecture_id': _lectureId,
        'course_id': 2,
        'title': 'Lecture 6: Deadlocks',
        'source_type': sourceType,
        'status': 'done',
        'created_at': '2026-12-20T10:00:00Z',
      };
    } else if (path.endsWith('/courses/2/topics')) {
      body = _topics;
    } else if (path.endsWith('/lectures/$_lectureId/chunks')) {
      body = _chunks(spoken: isSpoken);
    } else if (path.endsWith('/lectures/$_lectureId/summary')) {
      body = <String, Object?>{
        'lecture_id': _lectureId,
        'points': <Json>[
          {
            'chunk_id': isSpoken ? 'l7_a2' : 'l7_s002',
            'text': 'A semaphore counts free resources.',
          },
        ],
      };
    } else {
      return ResponseBody.fromString('{"detail":"Not found"}', 404);
    }
    return ResponseBody.fromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(body))),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _app(_Backend backend) => ProviderScope(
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
  child: const MaterialApp(
    locale: Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: LectureScreen(lectureId: _lectureId),
  ),
);

Future<void> _openContent(WidgetTester tester) async {
  await tester.tap(find.text('Content'));
  await tester.pumpAndSettle();
}

/// Unmounts the screen so its status poll stops before the test ends.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  testWidgets('summary sources name the time and Model C topic', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_Backend(sourceType: 'audio')));
    await tester.pumpAndSettle();

    expect(find.text('Source · 13:10 · Semaphores'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('topic chips filter the Content tab', (tester) async {
    await tester.pumpWidget(_app(_Backend(sourceType: 'audio')));
    await tester.pumpAndSettle();
    await _openContent(tester);

    expect(find.text('All · 4'), findsOneWidget);
    expect(find.text('Deadlocks · 2'), findsOneWidget);
    expect(find.text('Semaphores · 1'), findsOneWidget);
    expect(find.text('Questions from last week.'), findsOneWidget);
    // Each tagged excerpt names its topic beside its time.
    expect(find.text('12:40'), findsOneWidget);
    expect(find.text('Deadlocks'), findsNWidgets(2));

    await tester.tap(find.text('Deadlocks · 2'));
    await tester.pumpAndSettle();
    expect(find.text('A deadlock needs four conditions.'), findsOneWidget);
    expect(
      find.text('Break one condition to prevent deadlock.'),
      findsOneWidget,
    );
    expect(find.text('A semaphore counts free resources.'), findsNothing);
    expect(find.text('Questions from last week.'), findsNothing);

    await tester.tap(find.text('All · 4'));
    await tester.pumpAndSettle();
    expect(find.text('Questions from last week.'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('slide lectures show slide numbers, not times', (tester) async {
    await tester.pumpWidget(_app(_Backend(sourceType: 'slides')));
    await tester.pumpAndSettle();

    expect(find.text('Source · Slide 4 · Semaphores'), findsOneWidget);

    await _openContent(tester);
    expect(find.text('Slide 3'), findsOneWidget);
    expect(find.text('Slide 6'), findsOneWidget);
    expect(find.text('00:00'), findsNothing);
    await _close(tester);
  });
}
