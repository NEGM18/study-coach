import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/demo/demo_data.dart';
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

  StudyCoachApi build(DemoMode mode) {
    return StudyCoachApi(
      client: ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000',
        httpClientAdapter: adapter,
      ),
      store: DemoStore(),
      fallback: DemoFallback(
        mode: mode,
        liveTimeout: const Duration(milliseconds: 50),
        offlineDelay: Duration.zero,
      ),
    );
  }

  setUp(() => adapter = _MockHttpClientAdapter());

  test(
    'joining or adding a course is never made up in fallback mode',
    () async {
      when(() => adapter.fetch(any(), any(), any())).thenAnswer(
        (_) async =>
            _jsonResponse(<String, Object?>{'detail': 'x'}, statusCode: 503),
      );
      final api = build(DemoMode.fallback);
      // A read fails first, which skips the live API for the simulated calls.
      expect(await api.getCourses(), demoCourses);
      await expectLater(api.joinCourse(2), throwsA(isA<ApiException>()));
      await expectLater(api.createCourse('OS'), throwsA(isA<ApiException>()));
    },
  );

  test('returns live JSON when the API answers in time', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{
        'score': 0.8,
        'coverage': 1.0,
        'assessed_topic_count': 2,
        'topic_count': 2,
      }),
    );
    final readiness = await build(DemoMode.fallback)
        .getReadiness(1, const <int>[11, 12]);
    expect(readiness['score'], 0.8);
  });

  test("reads and makes a lecture's flashcards on the real API", () async {
    final card = <String, Object?>{
      'card_id': 3,
      'position': 1,
      'front': 'Which state can run next?',
      'back': 'Ready.',
      'chunk_id': 'c001',
      'start_s': 12.5,
    };
    when(() => adapter.fetch(any(), any(), any()))
        .thenAnswer((_) async => _jsonResponse(<Object?>[card]));
    final api = build(DemoMode.off);

    expect(await api.getLectureFlashcards(9), <Json>[card]);
    expect(await api.makeLectureFlashcards(9), <Json>[card]);

    final requests = verify(() => adapter.fetch(captureAny(), any(), any()))
        .captured
        .cast<RequestOptions>();
    expect(
      requests.map((r) => '${r.method} ${r.path}'),
      everyElement(endsWith('/lectures/9/flashcards')),
    );
    expect(requests.map((r) => r.method), <String>['GET', 'POST']);
    expect(requests.last.receiveTimeout, const Duration(seconds: 100));
  });

  test('making flashcards never answers with the sample deck', () async {
    when(() => adapter.fetch(any(), any(), any())).thenThrow(
      DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'offline',
      ),
    );
    final api = build(DemoMode.fallback);

    await expectLater(api.makeLectureFlashcards(9), throwsA(anything));
    expect(await api.getLectureFlashcards(9), isNotEmpty);
  });

  test('reads the private audio link of a recorded lecture', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async => _jsonResponse(<String, Object?>{
        'lecture_id': 29,
        'url': 'https://example.test/signed/29.m4a',
        'content_type': 'audio/mp4',
        'expires_in': 3600,
      }),
    );
    final audio = await build(DemoMode.off).getLectureAudio(29);
    expect(audio['url'], 'https://example.test/signed/29.m4a');
    final request =
        verify(() => adapter.fetch(captureAny(), any(), any())).captured.single
            as RequestOptions;
    expect(request.path, endsWith('/lectures/29/audio'));
  });

  test('a demo lecture has no recording to play', () async {
    final audio = await build(DemoMode.offline).getLectureAudio(demoLectureId);
    expect(audio['url'], isNull);
  });

  test('serves the sample lecture when the API is slow', () async {
    when(() => adapter.fetch(any(), any(), any()))
        .thenAnswer((_) => Completer<ResponseBody>().future);
    final lecture = await build(DemoMode.fallback).getLecture(demoLectureId);
    expect(lecture['status'], 'done');
    expect(lecture['title'], 'Lecture 3: Binary Search Trees');
  });

  test('serves simulated readiness with a null score on a 500', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async =>
          _jsonResponse(<String, Object?>{'detail': 'boom'}, statusCode: 500),
    );
    final readiness = await build(DemoMode.fallback)
        .getReadiness(demoCourseId, const <int>[]);
    expect(readiness['score'], isNull);
  });

  test('off mode surfaces ApiException', () async {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (_) async =>
          _jsonResponse(<String, Object?>{'detail': 'boom'}, statusCode: 500),
    );
    await expectLater(
      build(DemoMode.off).getCourses(),
      throwsA(isA<ApiException>()),
    );
  });

  test('offline mode runs the whole flow without the network', () async {
    final api = build(DemoMode.offline);
    final courses = await api.getCourses();
    expect(courses, hasLength(4));
    final transcript = await api.getLectureTranscript(demoLectureId);
    expect(transcript, isNotEmpty);
    final summary = await api.getLectureSummary(demoLectureId);
    expect(summary['points'], isNotEmpty);
    final questions = await api.getLectureQuestions(demoLectureId);
    final attempt = await api.recordQuizAttempt(<String, Object?>{
      'question_id': questions.first['question_id'],
      'attempt_order': 1,
      'selected_index': 2,
    });
    expect(attempt['is_correct'], isTrue);
    final readiness = await api.getReadiness(demoCourseId, const <int>[]);
    expect(readiness['score'], isNotNull);
    verifyNever(() => adapter.fetch(any(), any(), any()));
  });

  group('class invites', () {
    RequestOptions? sent;

    void answer(Object body, {int statusCode = 200}) {
      when(() => adapter.fetch(any(), any(), any())).thenAnswer((invocation) {
        sent = invocation.positionalArguments.first as RequestOptions;
        return Future<ResponseBody>.syncValue(
          _jsonResponse(body, statusCode: statusCode),
        );
      });
    }

    test('asks the server for the course invite', () async {
      answer(<String, Object?>{
        'course_id': 3,
        'code': 'K7QM2XPA',
        'url': 'studycoach://app/join/K7QM2XPA',
      });
      final invite = await build(DemoMode.off).getCourseInvite(3);
      expect(sent?.method, 'GET');
      expect(sent?.uri.path, '/api/v1/courses/3/invite');
      expect(invite['code'], 'K7QM2XPA');
    });

    test('joins by code with a POST', () async {
      answer(<String, Object?>{'course_id': 3, 'role': 'student'});
      final joined = await build(DemoMode.off).joinByInvite('K7QM2XPA');
      expect(sent?.method, 'POST');
      expect(sent?.uri.path, '/api/v1/invites/K7QM2XPA/join');
      expect(joined['course_id'], 3);
    });

    test('never makes up an invite when the server fails', () async {
      answer(<String, Object?>{'detail': 'down'}, statusCode: 503);
      await expectLater(
        build(DemoMode.fallback).getCourseInvite(3),
        throwsA(anything),
      );
      await expectLater(
        build(DemoMode.fallback).getInvite('K7QM2XPA'),
        throwsA(anything),
      );
    });
  });
}
