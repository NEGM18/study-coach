import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/state/session_expiry.dart';

/// Answers every request with [status], or with [then] after the first.
class _Status implements HttpClientAdapter {
  new(this.status, {this.then});

  final int status;
  final int? then;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode('{"detail":"x"}')),
    requests++ == 0 ? status : then ?? status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  test('a 401 from the API reports the ended session', () async {
    var calls = 0;
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: _Status(401),
      onUnauthorized: () async {
        calls++;
        return false;
      },
    );
    await expectLater(client.get<Object?>('/me'), throwsA(isA<ApiException>()));
    expect(calls, 1);
  });

  test('a refused call is sent again once with the fresh token', () async {
    final adapter = _Status(401, then: 200);
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: adapter,
      onUnauthorized: () async => true,
    );
    final response = await client.get<Object?>('/courses');
    expect(response.statusCode, 200);
    expect(adapter.requests, 2);
  });

  test('a call refused twice fails instead of looping', () async {
    final adapter = _Status(401);
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: adapter,
      onUnauthorized: () async => true,
    );
    await expectLater(client.get<Object?>('/me'), throwsA(isA<ApiException>()));
    expect(adapter.requests, 2);
  });

  test('a streamed body is not sent twice', () async {
    final adapter = _Status(401, then: 200);
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: adapter,
      onUnauthorized: () async => true,
    );
    await expectLater(
      client.put<Object?>('/part', data: Stream<List<int>>.value(<int>[1])),
      throwsA(isA<ApiException>()),
    );
    expect(adapter.requests, 1);
  });

  test('other errors do not', () async {
    var calls = 0;
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: _Status(403),
      onUnauthorized: () async {
        calls++;
        return false;
      },
    );
    await expectLater(client.get<Object?>('/me'), throwsA(isA<ApiException>()));
    expect(calls, 0);
  });

  ProviderContainer container({required bool canRefresh}) {
    final container = ProviderContainer(
      overrides: [
        sessionRefresherProvider.overrideWithValue(() async => canRefresh),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('only a server account can expire, and signing in clears it', () async {
    final c = container(canRefresh: false);
    final expiry = c.read(sessionExpiryProvider.notifier);

    c.read(sessionProvider.notifier).signIn(name: 'Omar');
    await expiry.expire();
    expect(c.read(sessionExpiryProvider), isFalse);

    c
        .read(sessionProvider.notifier)
        .startAccount(name: 'Omar', email: 'o@example.com');
    await expiry.expire();
    expect(c.read(sessionExpiryProvider), isTrue);

    expiry.clear();
    expect(c.read(sessionExpiryProvider), isFalse);
  });

  test('a token that only needed refreshing is not an ended session', () async {
    final c = container(canRefresh: true);
    c
        .read(sessionProvider.notifier)
        .startAccount(name: 'Omar', email: 'o@example.com');

    final isRefreshed = await c.read(sessionExpiryProvider.notifier).expire();

    expect(isRefreshed, isTrue);
    expect(c.read(sessionExpiryProvider), isFalse);
  });
}
