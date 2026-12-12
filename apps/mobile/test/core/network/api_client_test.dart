import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/network/api_client.dart';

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
  setUpAll(() {
    registerFallbackValue(_FakeRequestOptions());
  });

  group('normalizeApiBaseUrl', () {
    test('appends /api/v1 to bare origin and strips trailing slashes', () {
      expect(
        normalizeApiBaseUrl('http://10.0.2.2:8000'),
        'http://10.0.2.2:8000/api/v1',
      );
      expect(
        normalizeApiBaseUrl('http://10.0.2.2:8000/'),
        'http://10.0.2.2:8000/api/v1',
      );
      expect(
        normalizeApiBaseUrl('https://api.studycoach.example.com///'),
        'https://api.studycoach.example.com/api/v1',
      );
    });

    test('preserves single /api/v1 when API_BASE_URL already includes it', () {
      expect(
        normalizeApiBaseUrl('http://10.0.2.2:8000/api/v1'),
        'http://10.0.2.2:8000/api/v1',
      );
      expect(
        normalizeApiBaseUrl('http://10.0.2.2:8000/api/v1/'),
        'http://10.0.2.2:8000/api/v1',
      );
    });
  });

  group('ApiClient', () {
    late _MockHttpClientAdapter adapter;

    setUp(() {
      adapter = _MockHttpClientAdapter();
    });

    test('resolves request URI against normalized base URL', () async {
      RequestOptions? capturedOptions;
      when(() => adapter.fetch(any(), any(), any()))
          .thenAnswer((invocation) async {
            capturedOptions =
                invocation.positionalArguments.first as RequestOptions;
            return _jsonResponse(<String, Object?>{'status': 'ok'});
          });

      final bareOriginClient = ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000/',
        httpClientAdapter: adapter,
      );
      expect(bareOriginClient.baseUrl, 'http://10.0.2.2:8000/api/v1');

      await bareOriginClient.get<Map<String, dynamic>>('/health');
      expect(
        capturedOptions?.uri.toString(),
        'http://10.0.2.2:8000/api/v1/health',
      );

      final suffixedClient = ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000/api/v1/',
        httpClientAdapter: adapter,
      );
      expect(suffixedClient.baseUrl, 'http://10.0.2.2:8000/api/v1');

      await suffixedClient.get<Map<String, dynamic>>('/health');
      expect(
        capturedOptions?.uri.toString(),
        'http://10.0.2.2:8000/api/v1/health',
      );
    });

    test('attaches Authorization Bearer header when token exists and omits when null', () async {
      String? currentToken = 'test-jwt-token';
      final capturedHeaders = <Map<String, dynamic>>[];

      when(() => adapter.fetch(any(), any(), any())).thenAnswer((
        invocation,
      ) async {
        final options = invocation.positionalArguments.first as RequestOptions;
        capturedHeaders.add(Map<String, dynamic>.from(options.headers));
        return _jsonResponse(<String, Object?>{'ok': true});
      });

      final client = ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000',
        tokenGetter: () => currentToken,
        httpClientAdapter: adapter,
      );

      await client.get<Map<String, dynamic>>('/courses');
      expect(capturedHeaders.single['Authorization'], 'Bearer test-jwt-token');

      currentToken = null;
      await client.get<Map<String, dynamic>>('/courses');
      expect(capturedHeaders.last.containsKey('Authorization'), isFalse);
    });

    test('maps 401, 404, and 500 responses to typed ApiException', () async {
      Future<void> expectStatusMapping({
        required int statusCode,
        required Map<String, Object?> payload,
        required String expectedMessage,
        required void Function(ApiException error) extraAssertions,
      }) async {
        when(() => adapter.fetch(any(), any(), any())).thenAnswer(
          (_) async => _jsonResponse(payload, statusCode: statusCode),
        );

        final client = ApiClient(
          apiBaseUrl: 'http://10.0.2.2:8000',
          httpClientAdapter: adapter,
        );

        await expectLater(
          () => client.get<Map<String, dynamic>>('/resource'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.kind, 'kind', ApiErrorKind.badResponse)
                .having((e) => e.statusCode, 'statusCode', statusCode)
                .having((e) => e.message, 'message', expectedMessage)
                .having(
                  (e) {
                    extraAssertions(e);
                    return true;
                  },
                  'status helpers',
                  isTrue,
                ),
          ),
        );
      }

      await expectStatusMapping(
        statusCode: 401,
        payload: <String, Object?>{'detail': 'Invalid or expired token'},
        expectedMessage: 'Invalid or expired token',
        extraAssertions: (error) {
          expect(error.isUnauthorized, isTrue);
          expect(error.isNotFound, isFalse);
          expect(error.isServerError, isFalse);
        },
      );

      await expectStatusMapping(
        statusCode: 404,
        payload: <String, Object?>{'detail': 'Lecture not found'},
        expectedMessage: 'Lecture not found',
        extraAssertions: (error) {
          expect(error.isNotFound, isTrue);
          expect(error.isUnauthorized, isFalse);
        },
      );

      await expectStatusMapping(
        statusCode: 500,
        payload: <String, Object?>{'message': 'Internal server error'},
        expectedMessage: 'Internal server error',
        extraAssertions: (error) {
          expect(error.isServerError, isTrue);
        },
      );
    });

    test('maps timeout and connection errors to typed ApiException', () async {
      final client = ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000',
        httpClientAdapter: adapter,
      );

      when(() => adapter.fetch(any(), any(), any())).thenAnswer((
        invocation,
      ) async {
        final options = invocation.positionalArguments.first as RequestOptions;
        throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 15),
          requestOptions: options,
        );
      });

      await expectLater(
        () => client.get<Map<String, dynamic>>('/lectures'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.timeout)
              .having((e) => e.statusCode, 'statusCode', isNull),
        ),
      );

      when(() => adapter.fetch(any(), any(), any())).thenAnswer((
        invocation,
      ) async {
        final options = invocation.positionalArguments.first as RequestOptions;
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Connection refused',
        );
      });

      await expectLater(
        () => client.post<Map<String, dynamic>>(
          '/quiz-attempts',
          data: <String, Object?>{'is_correct': true},
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.connection)
              .having(
                (e) => e.message,
                'message',
                contains('Connection refused'),
              ),
        ),
      );
    });

    test(
      'maps cancellation and unknown errors to typed ApiException',
      () async {
        final client = ApiClient(
          apiBaseUrl: 'http://10.0.2.2:8000',
          httpClientAdapter: adapter,
        );

        when(() => adapter.fetch(any(), any(), any()))
            .thenAnswer((invocation) async {
              final options =
                  invocation.positionalArguments.first as RequestOptions;
              throw DioException.requestCancelled(
                requestOptions: options,
                reason: 'User navigated away',
              );
            });

        await expectLater(
          () => client.get<Map<String, dynamic>>('/lectures'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiErrorKind.cancelled,
            ),
          ),
        );

        when(() => adapter.fetch(any(), any(), any()))
            .thenAnswer((invocation) async {
              final options =
                  invocation.positionalArguments.first as RequestOptions;
              throw DioException(
                requestOptions: options,
                error: StateError('Unexpected stream failure'),
              );
            });

        await expectLater(
          () => client.delete<Map<String, dynamic>>('/lectures/1'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.kind, 'kind', ApiErrorKind.unknown)
                .having(
                  (e) => e.message,
                  'message',
                  contains('Unexpected stream failure'),
                ),
          ),
        );
      },
    );
  });
}
