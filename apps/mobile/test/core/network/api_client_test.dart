import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/api_exception.dart';

typedef _AdapterHandler =
    ResponseBody Function(RequestOptions options, Uint8List? bodyBytes);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _AdapterHandler _handler;
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<Uint8List> requestBodies = <Uint8List>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    Uint8List? collected;
    if (requestStream != null) {
      final builder = BytesBuilder(copy: false);
      await requestStream.forEach(builder.add);
      collected = builder.takeBytes();
      requestBodies.add(collected);
    }
    return _handler(options, collected);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  const testConfig = AppConfig(
    flavor: AppFlavor.dev,
    apiBaseUrl: 'https://staging.studycoach.test/api/v1',
    supabaseUrl: 'https://example.supabase.co',
    supabaseAnonKey: 'anon-public-key',
  );

  group('ApiClient', () {
    test(
      'injects Bearer token on protected routes and skips it on /health',
      () async {
        final adapter = _FakeHttpClientAdapter((options, _) {
          if (options.path == '/health') {
            return _jsonResponse(<String, Object?>{'status': 'ok'});
          }
          return _jsonResponse(<Map<String, Object?>>[
            <String, Object?>{'course_id': 1, 'code': 'os'},
          ]);
        });

        final client = ApiClient.fromConfig(
          config: testConfig,
          tokenReader: () => 'jwt-token-123',
          httpClientAdapter: adapter,
        );

        final isHealthy = await client.checkHealth();
        final courses = await client.getJsonList('/courses');

        expect(isHealthy, isTrue);
        expect(courses.single['code'], 'os');
        expect(
          adapter.requests[0].headers.containsKey('Authorization'),
          isFalse,
        );
        expect(
          adapter.requests[1].headers['Authorization'],
          'Bearer jwt-token-123',
        );
      },
    );

    test(
      'posts raw binary bytes with explicit Content-Type and query params',
      () async {
        final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.4 sample'));
        final adapter = _FakeHttpClientAdapter((options, _) {
          return _jsonResponse(<String, Object?>{
            'lecture_id': 7,
            'job_id': 11,
            'status': 'pending',
          }, statusCode: 202);
        });

        final client = ApiClient.fromConfig(
          config: testConfig,
          tokenReader: () => 'jwt-upload',
          httpClientAdapter: adapter,
        );

        final result = await client.postBytes(
          '/lectures',
          bytes: pdfBytes,
          contentType: 'application/pdf',
          queryParameters: <String, Object?>{
            'course_id': 2,
            'title': 'Intro to OS',
            'source_type': 'pdf',
          },
        );

        expect(result['lecture_id'], 7);
        expect(adapter.requests.single.queryParameters['course_id'], 2);
        expect(
          adapter.requests.single.headers[Headers.contentTypeHeader],
          'application/pdf',
        );
        expect(adapter.requestBodies.single, pdfBytes);
      },
    );

    test(
      'forbids absolute external URLs to enforce /api/v1-only networking',
      () async {
        final adapter = _FakeHttpClientAdapter(
          (_, _) => _jsonResponse(<String, Object?>{}),
        );
        final client = ApiClient.fromConfig(
          config: testConfig,
          httpClientAdapter: adapter,
        );

        await expectLater(
          () => client.getJson('https://generativelanguage.googleapis.com/v1'),
          throwsArgumentError,
        );
      },
    );

    test(
      'maps HTTP error codes and FastAPI validation payloads to ApiException',
      () async {
        final cases = <(int, Object, ApiErrorKind, String)>[
          (
            401,
            <String, Object?>{'detail': 'Valid bearer token required'},
            ApiErrorKind.unauthorized,
            'Valid bearer token required',
          ),
          (
            403,
            <String, Object?>{'detail': 'Course membership required'},
            ApiErrorKind.forbidden,
            'Course membership required',
          ),
          (
            404,
            <String, Object?>{'detail': 'Lecture not found'},
            ApiErrorKind.notFound,
            'Lecture not found',
          ),
          (
            409,
            <String, Object?>{
              'detail': 'An attempt with this order already exists',
            },
            ApiErrorKind.conflict,
            'An attempt with this order already exists',
          ),
          (
            413,
            <String, Object?>{'detail': 'Lecture exceeds the upload limit'},
            ApiErrorKind.payloadTooLarge,
            'Lecture exceeds the upload limit',
          ),
          (
            415,
            <String, Object?>{'detail': 'Unsupported content type'},
            ApiErrorKind.unsupportedMediaType,
            'Unsupported content type',
          ),
          (
            422,
            <String, Object?>{
              'detail': <Map<String, Object?>>[
                <String, Object?>{'msg': 'Field required'},
              ],
            },
            ApiErrorKind.validation,
            'Field required',
          ),
          (
            503,
            <String, Object?>{'detail': 'Backend temporarily unavailable'},
            ApiErrorKind.server,
            'Backend temporarily unavailable',
          ),
        ];

        for (final (statusCode, body, expectedKind, expectedDetail) in cases) {
          final adapter = _FakeHttpClientAdapter(
            (_, _) => _jsonResponse(body, statusCode: statusCode),
          );
          final client = ApiClient.fromConfig(
            config: testConfig,
            httpClientAdapter: adapter,
          );

          await expectLater(
            () => client.getJson('/courses'),
            throwsA(
              isA<ApiException>()
                  .having((e) => e.kind, 'kind', expectedKind)
                  .having((e) => e.statusCode, 'statusCode', statusCode)
                  .having((e) => e.detail, 'detail', expectedDetail),
            ),
          );
        }
      },
    );

    test('maps connection errors to ApiErrorKind.network', () async {
      final error = DioException.connectionError(
        requestOptions: RequestOptions(path: '/health'),
        reason: 'Socket closed',
      );
      final mapped = ApiClient.mapDioException(error);

      expect(mapped.kind, ApiErrorKind.network);
      expect(mapped.statusCode, isNull);
    });

    test(
      'serializes repeated query parameters as multi format for FastAPI',
      () async {
        final adapter = _FakeHttpClientAdapter((options, _) {
          return _jsonResponse(<String, Object?>{
            'score': 0.75,
            'coverage': 1.0,
            'assessed_topic_count': 2,
            'topic_count': 2,
          });
        });

        final client = ApiClient.fromConfig(
          config: testConfig,
          tokenReader: () => 'jwt-readiness',
          httpClientAdapter: adapter,
        );

        final result = await client.getJson(
          '/courses/2/readiness',
          queryParameters: <String, Object?>{
            'topic_ids': <int>[201, 204],
          },
        );

        expect(result['score'], 0.75);
        expect(
          adapter.requests.single.uri.query,
          'topic_ids=201&topic_ids=204',
        );
      },
    );
  });
}
