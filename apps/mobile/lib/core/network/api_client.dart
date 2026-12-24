import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/state/session_expiry.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

export 'package:study_coach/core/network/api_exception.dart';

typedef AccessTokenGetter = FutureOr<String?> Function();

String normalizeApiBaseUrl(String apiBaseUrl) {
  var normalized = apiBaseUrl.trim();
  while (normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  if (normalized.isEmpty) {
    return '/api/v1';
  }
  if (normalized.endsWith('/api/v1')) {
    return normalized;
  }
  return '$normalized/api/v1';
}

class ApiClient {
  new({
    required String apiBaseUrl,
    this.tokenGetter,
    this.reachability,
    this.onUnauthorized,
    Dio? dio,
    HttpClientAdapter? httpClientAdapter,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: normalizeApiBaseUrl(apiBaseUrl),
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 60),
               // Lecture uploads can be tens of MB on mobile data.
               sendTimeout: const Duration(minutes: 5),
               headers: <String, Object?>{
                 Headers.acceptHeader: Headers.jsonContentType,
               },
             ),
           ) {
    if (dio != null) {
      _dio.options.baseUrl = normalizeApiBaseUrl(apiBaseUrl);
    }
    if (httpClientAdapter != null) {
      _dio.httpClientAdapter = httpClientAdapter;
    }
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final rawToken = await tokenGetter?.call();
          final token = rawToken?.trim();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          } else {
            options.headers.remove('Authorization');
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final AccessTokenGetter? tokenGetter;

  /// Told after each call whether the server could be reached.
  final Reachability? reachability;

  /// Called when the API answers 401: the token is out of date or the
  /// account's session has ended. Returns true when a fresh token was had;
  /// the refused call is then sent once more.
  final Future<bool> Function()? onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _guard(
      () => _dio.get<T>(
        path,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  /// [onSendProgress] reports bytes sent so far and the total, for uploads.
  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) {
    return _guard(
      () => _dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
      ),
      canRepeat: data is! Stream,
    );
  }

  /// [onSendProgress] reports bytes sent so far and the total, for uploads.
  Future<Response<T>> put<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) {
    return _guard(
      () => _dio.put<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
      ),
      canRepeat: data is! Stream,
    );
  }

  Future<Response<T>> patch<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _guard(
      () => _dio.patch<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<Response<T>> delete<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _guard(
      () => _dio.delete<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  /// [canRepeat] is false for a body that can only be read once (a stream).
  Future<Response<T>> _guard<T>(
    Future<Response<T>> Function() request, {
    bool canRepeat = true,
  }) async {
    try {
      final response = await request();
      reachability?.report(isReachable: true);
      return response;
    } on DioException catch (error) {
      final exception = ApiException.fromDioException(error);
      if (exception.kind != ApiErrorKind.cancelled) {
        // An error answer still means the server is there.
        reachability?.report(isReachable: !isConnectionProblem(exception));
      }
      if (exception.statusCode == 401) {
        final isRefreshed = await onUnauthorized?.call() ?? false;
        if (isRefreshed && canRepeat) {
          return await _guard(request, canRepeat: false);
        }
      }
      throw exception;
    }
  }
}

String? _readSupabaseAccessToken() {
  try {
    return Supabase.instance.client.auth.currentSession?.accessToken;
  } on Object {
    return null;
  }
}

final accessTokenGetterProvider = Provider<AccessTokenGetter>((ref) {
  return _readSupabaseAccessToken;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final tokenGetter = ref.watch(accessTokenGetterProvider);
  return ApiClient(
    apiBaseUrl: config.apiBaseUrl,
    tokenGetter: tokenGetter,
    reachability: ref.watch(reachabilityProvider),
    onUnauthorized: () => ref.read(sessionExpiryProvider.notifier).expire(),
  );
});
