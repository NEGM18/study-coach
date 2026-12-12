import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

export 'package:study_coach/core/network/api_exception.dart';

typedef Json = Map<String, dynamic>;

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
    void Function()? unauthorized,
    Dio? dio,
    HttpClientAdapter? httpClientAdapter,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: normalizeApiBaseUrl(apiBaseUrl),
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(minutes: 4),
               followRedirects: false,
               listFormat: ListFormat.multi,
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
        onError: (error, handler) async {
          if (unauthorized != null &&
              error.response?.statusCode == 401 &&
              error.requestOptions.headers['Authorization'] ==
                  'Bearer ${await tokenGetter?.call()}') {
            unauthorized();
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final AccessTokenGetter? tokenGetter;

  String get baseUrl => _dio.options.baseUrl;

  void close() => _dio.close(force: true);

  Future<List<T>> list<T>(
    String path,
    T Function(Json) decode, {
    Json? query,
  }) async {
    final result = await get<List<dynamic>>(path, queryParameters: query);
    return result.data!.cast<Json>().map(decode).toList();
  }

  Future<Json> getJson(String path, {Json? query}) async =>
      (await get<Json>(path, queryParameters: query)).data!;
  Future<Json> postJson(String path, Json body) async =>
      (await post<Json>(path, data: body)).data!;

  Future<int> upload({
    required Stream<List<int>> bytes,
    required int length,
    required String mime,
    required Json query,
    required void Function(int, int) progress,
    required CancelToken cancel,
  }) async {
    final response = await _guard(
      () => _dio.post<Json>(
        '/lectures',
        data: bytes,
        queryParameters: query,
        cancelToken: cancel,
        onSendProgress: progress,
        options: Options(
          contentType: mime,
          headers: {Headers.contentLengthHeader: length},
        ),
      ),
    );
    return response.data!['lecture_id'] as int;
  }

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

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _guard(
      () => _dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<Response<T>> put<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _guard(
      () => _dio.put<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      ),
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

  Future<Response<T>> _guard<T>(Future<Response<T>> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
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
  return ApiClient(apiBaseUrl: config.apiBaseUrl, tokenGetter: tokenGetter);
});
