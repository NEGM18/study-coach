import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/state/session_expiry.dart';

/// Answers every request with [status].
class _Status implements HttpClientAdapter {
  new(this.status);

  final int status;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode('{"detail":"x"}')),
    status,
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
      onUnauthorized: () => calls++,
    );
    await expectLater(client.get<Object?>('/me'), throwsA(isA<ApiException>()));
    expect(calls, 1);
  });

  test('other errors do not', () async {
    var calls = 0;
    final client = ApiClient(
      apiBaseUrl: 'http://10.0.2.2:8000',
      httpClientAdapter: _Status(403),
      onUnauthorized: () => calls++,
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

    await c.read(sessionExpiryProvider.notifier).expire();

    expect(c.read(sessionExpiryProvider), isFalse);
  });
}
