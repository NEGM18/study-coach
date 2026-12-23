import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/offline/offline_cache.dart';
import 'package:study_coach/core/offline/outbox.dart';

/// A server that can be switched off: then every call fails like a phone
/// without a connection.
class SwitchableServer implements HttpClientAdapter {
  bool isOnline = true;

  /// Answers by "METHOD /path" (without /api/v1); anything else is 404.
  final Map<String, Object Function(RequestOptions options)> routes =
      <String, Object Function(RequestOptions options)>{};

  /// Status codes to answer with instead, by "METHOD /path".
  final Map<String, int> errors = <String, int>{};
  final List<String> calls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    final key = '${options.method} $path';
    calls.add(key);
    if (!isOnline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'offline',
      );
    }
    final error = errors[key];
    if (error != null) {
      return _json(<String, Object?>{'detail': 'refused'}, error);
    }
    final route = routes[key];
    if (route == null) {
      return _json(<String, Object?>{'detail': 'Not found'}, 404);
    }
    return _json(route(options), 200);
  }

  static ResponseBody _json(Object body, int status) => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

class MemoryOfflineCache implements OfflineCache {
  final Map<String, String> values = <String, String>{};

  @override
  Future<Object?> read(String key) async {
    final raw = values[key];
    return raw == null ? null : jsonDecode(raw);
  }

  @override
  Future<void> write(String key, Object? value) async =>
      values[key] = jsonEncode(value);

  @override
  Future<List<String>> keys(String prefix) async => <String>[
    for (final key in values.keys)
      if (key.startsWith(prefix)) key,
  ];

  @override
  Future<void> clear() async => values.clear();
}

class MemoryOutboxStore implements OutboxStore {
  final Map<String, List<Map<String, Object?>>> boxes =
      <String, List<Map<String, Object?>>>{};

  @override
  Future<List<Map<String, Object?>>> load(String box) async =>
      <Map<String, Object?>>[
        for (final item in boxes[box] ?? const <Map<String, Object?>>[])
          Map<String, Object?>.of(item),
      ];

  @override
  Future<void> save(String box, List<Map<String, Object?>> items) async =>
      boxes[box] = <Map<String, Object?>>[
        for (final item in items) Map<String, Object?>.of(item),
      ];
}

/// The app's network and offline providers on top of [server].
ProviderContainer offlineContainer(
  SwitchableServer server,
  MemoryOfflineCache cache,
  MemoryOutboxStore outbox, {
  List<dynamic> extra = const <dynamic>[],
}) {
  return ProviderContainer(
    overrides: [
      apiClientProvider.overrideWith(
        (ref) => ApiClient(
          apiBaseUrl: 'http://api.test',
          httpClientAdapter: server,
          tokenGetter: () => 'token',
          reachability: ref.watch(reachabilityProvider),
        ),
      ),
      studyCoachApiProvider.overrideWith(
        (ref) => StudyCoachApi(
          client: ref.watch(apiClientProvider),
          store: DemoStore(),
          fallback: DemoFallback(
            mode: DemoMode.off,
            liveTimeout: const Duration(seconds: 5),
          ),
          cache: cache,
        ),
      ),
      offlineCacheProvider.overrideWithValue(cache),
      outboxStoreProvider.overrideWithValue(outbox),
      ...extra.cast(),
    ],
  );
}
