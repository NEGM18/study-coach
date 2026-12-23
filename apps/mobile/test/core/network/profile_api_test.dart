import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

class _MockHttpClientAdapter extends Mock implements HttpClientAdapter;

class _FakeRequestOptions extends Fake implements RequestOptions;

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  setUpAll(() => registerFallbackValue(_FakeRequestOptions()));

  late _MockHttpClientAdapter adapter;

  StudyCoachApi build(DemoMode mode) => StudyCoachApi(
    client: ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: adapter,
    ),
    store: DemoStore(),
    fallback: DemoFallback(
      mode: mode,
      liveTimeout: const Duration(milliseconds: 200),
      offlineDelay: Duration.zero,
    ),
  );

  RequestOptions lastRequest() =>
      verify(() => adapter.fetch(captureAny(), any(), any())).captured.single
          as RequestOptions;

  setUp(() => adapter = _MockHttpClientAdapter());

  test('reads the profile from GET /me', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async =>
          _jsonResponse(<String, Object?>{'user_id': 'u1', 'streak_days': 3}),
    );
    final profile = await build(DemoMode.off).getProfile();
    expect(profile['streak_days'], 3);
    final request = lastRequest();
    expect(request.method, 'GET');
    expect(request.path, endsWith('/me'));
  });

  test('saves an exam date with PUT /exam-dates/{course}', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{
        'course_id': 2,
        'exam_on': '2027-01-15',
      }),
    );
    await build(DemoMode.off).setExamDate(2, '2027-01-15');
    final request = lastRequest();
    expect(request.method, 'PUT');
    expect(request.path, endsWith('/exam-dates/2'));
    expect(request.data, <String, Object?>{'exam_on': '2027-01-15'});
  });

  test('sends profile changes with PATCH /me', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{'user_id': 'u1'}),
    );
    await build(DemoMode.off)
        .updateProfile(<String, Object?>{'daily_minutes': 45});
    final request = lastRequest();
    expect(request.method, 'PATCH');
    expect(request.data, <String, Object?>{'daily_minutes': 45});
  });

  test('posts a study session and takes it back by key', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{'streak_days': 1}),
    );
    final api = build(DemoMode.off);
    await api.addStudySession(
      source: 'plan_task',
      sourceKey: '2-14-practice',
      courseId: 2,
      minutes: 20,
    );
    var request = lastRequest();
    expect(request.method, 'POST');
    expect(request.data, <String, Object?>{
      'source': 'plan_task',
      'source_key': '2-14-practice',
      'course_id': 2,
      'minutes': 20,
    });

    await api.removeStudySession(
      source: 'plan_task',
      sourceKey: '2-14-practice',
    );
    request = lastRequest();
    expect(request.method, 'DELETE');
    expect(request.path, endsWith('/study-sessions'));
    expect(request.queryParameters, <String, Object?>{
      'source': 'plan_task',
      'source_key': '2-14-practice',
    });
  });

  test('fallback mode does not fake a profile when the API is down', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{}, statusCode: 503),
    );
    await expectLater(
      build(DemoMode.fallback).getProfile(),
      throwsA(isA<ApiException>()),
    );
  });

  test('offline demo mode answers with an empty profile', () async {
    final profile = await build(DemoMode.offline).getProfile();
    expect(profile, isEmpty);
    verifyNever(() => adapter.fetch(any(), any(), any()));
  });
}
