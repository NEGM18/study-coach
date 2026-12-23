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
import 'package:study_coach/features/lectures/data/lecture_retry_service.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const int _lectureId = 9;

/// A lecture whose processing failed, and a retry endpoint that answers
/// [retryStatus].
class _Backend implements HttpClientAdapter {
  new({this.retryStatus = 202});

  final int retryStatus;
  int retryCalls = 0;
  String status = 'failed';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path.endsWith('/lectures/$_lectureId/retry') &&
        options.method == 'POST') {
      retryCalls++;
      if (retryStatus == 202) status = 'processing';
      return _json(
        retryStatus == 202
            ? <String, Object?>{
                'lecture_id': _lectureId,
                'status': 'processing',
                'stage': 'queued',
                'retries': 1,
                'retries_left': 2,
              }
            : <String, Object?>{
                'detail': 'This lecture was tried too many times',
                'reason': 'retry_limit',
              },
        retryStatus,
      );
    }
    if (path.endsWith('/lectures/$_lectureId')) {
      return _json(<String, Object?>{
        'lecture_id': _lectureId,
        'course_id': 2,
        'title': 'Lecture 3: Paging',
        'source_type': 'audio',
        'status': status,
        'stage': status == 'failed' ? 'failed' : 'queued',
        'created_at': '2026-12-20T10:00:00Z',
      }, 200);
    }
    return _json(<String, Object?>{'detail': 'Not found'}, 404);
  }

  ResponseBody _json(Object body, int code) => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    code,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

StudyCoachApi _api(_Backend backend) => StudyCoachApi(
  client: ApiClient(
    apiBaseUrl: 'http://10.0.2.2:8000',
    httpClientAdapter: backend,
  ),
  fallback: DemoFallback(
    mode: DemoMode.off,
    liveTimeout: const Duration(seconds: 1),
  ),
  store: DemoStore(),
);

Widget _app(_Backend backend) => ProviderScope(
  overrides: [studyCoachApiProvider.overrideWithValue(_api(backend))],
  child: const MaterialApp(
    locale: Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: LectureScreen(lectureId: _lectureId),
  ),
);

void main() {
  test('a 429 means the student should upload a clearer file', () async {
    final service = LectureRetryService(_api(_Backend(retryStatus: 429)));
    expect(await service.retry(_lectureId), LectureRetryOutcome.limitReached);
  });

  test('a 409 means it is already running again', () async {
    final service = LectureRetryService(_api(_Backend(retryStatus: 409)));
    expect(await service.retry(_lectureId), LectureRetryOutcome.started);
  });

  test('a server error is reported as failed', () async {
    final service = LectureRetryService(_api(_Backend(retryStatus: 500)));
    expect(await service.retry(_lectureId), LectureRetryOutcome.failed);
  });

  testWidgets('a failed lecture offers try again and starts it', (
    tester,
  ) async {
    final backend = _Backend();
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    expect(find.text('Processing failed'), findsOneWidget);
    expect(find.text('Upload a clearer file'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(backend.retryCalls, 1);
    expect(find.text('Processing failed'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('after the last try only a clearer file is offered', (
    tester,
  ) async {
    final backend = _Backend(retryStatus: 429);
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Try again'), findsNothing);
    expect(find.text('Upload a clearer file'), findsOneWidget);
    expect(find.textContaining('We tried this file 3 times'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
