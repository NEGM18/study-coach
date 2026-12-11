import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Headers;

typedef AccessTokenReader = FutureOr<String?> Function();

class ApiClient {
  ApiClient({required Dio dio, AccessTokenReader? tokenReader})
    : _dio = dio,
      _tokenReader = tokenReader {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final includeAuth = options.extra['requiresAuth'] != false;
          if (includeAuth && _tokenReader != null) {
            final token = (await _tokenReader())?.trim();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  factory ApiClient.fromConfig({
    required AppConfig config,
    AccessTokenReader? tokenReader,
    HttpClientAdapter? httpClientAdapter,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: config.apiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 60),
        listFormat: ListFormat.multi,
        headers: const <String, Object?>{'Accept': 'application/json'},
      ),
    );
    if (httpClientAdapter != null) {
      dio.httpClientAdapter = httpClientAdapter;
    }
    return ApiClient(dio: dio, tokenReader: tokenReader);
  }

  final Dio _dio;
  final AccessTokenReader? _tokenReader;

  Future<bool> checkHealth() async {
    final json = await getJson('/health', requiresAuth: false);
    return json['status'] == 'ok';
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
  }) async {
    final response = await _send<Object?>(
      () => _dio.get<Object?>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: Options(
          extra: <String, Object?>{'requiresAuth': requiresAuth},
        ),
      ),
    );
    return _expectMap(response.data);
  }

  Future<List<Map<String, dynamic>>> getJsonList(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
  }) async {
    final response = await _send<Object?>(
      () => _dio.get<Object?>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: Options(
          extra: <String, Object?>{'requiresAuth': requiresAuth},
        ),
      ),
    );
    return _expectMapList(response.data);
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
  }) async {
    final response = await _send<Object?>(
      () => _dio.post<Object?>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: Options(
          contentType: Headers.jsonContentType,
          extra: <String, Object?>{'requiresAuth': requiresAuth},
        ),
      ),
    );
    return _expectMap(response.data);
  }

  Future<Map<String, dynamic>> postBytes(
    String path, {
    required Uint8List bytes,
    required String contentType,
    Map<String, dynamic>? queryParameters,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
    bool requiresAuth = true,
  }) async {
    final response = await _send<Object?>(
      () => _dio.post<Object?>(
        _normalizePath(path),
        data: Stream.fromIterable(<Uint8List>[bytes]),
        queryParameters: queryParameters,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
        options: Options(
          headers: <String, Object?>{
            Headers.contentTypeHeader: contentType,
            Headers.contentLengthHeader: bytes.length,
          },
          extra: <String, Object?>{'requiresAuth': requiresAuth},
        ),
      ),
    );
    return _expectMap(response.data);
  }

  Future<Response<T>> _send<T>(Future<Response<T>> Function() request) async {
    if (_dio.options.baseUrl.trim().isEmpty) {
      throw const ApiException(
        kind: ApiErrorKind.network,
        detail: 'API_BASE_URL is empty',
      );
    }
    try {
      return await request();
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  static String _normalizePath(String path) {
    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      throw ArgumentError.value(
        path,
        'path',
        'ApiClient only accepts relative /api/v1 paths, never external URLs.',
      );
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  static Map<String, dynamic> _expectMap(Object? payload) {
    if (payload is Map<String, dynamic>) {
      return payload;
    }
    if (payload is Map) {
      return payload.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const ApiException(
      kind: ApiErrorKind.server,
      detail: 'Expected a JSON object from /api/v1',
    );
  }

  static List<Map<String, dynamic>> _expectMapList(Object? payload) {
    if (payload is List) {
      return payload.map(_expectMap).toList(growable: false);
    }
    throw const ApiException(
      kind: ApiErrorKind.server,
      detail: 'Expected a JSON array from /api/v1',
    );
  }

  static ApiException mapDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
        return ApiException(kind: ApiErrorKind.network, detail: error.message);
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        if (error.response == null) {
          return ApiException(
            kind: ApiErrorKind.network,
            detail: error.message,
          );
        }
      case DioExceptionType.badResponse:
        break;
    }

    final statusCode = error.response?.statusCode;
    final detail = _extractDetail(error.response?.data);
    final kind = switch (statusCode) {
      401 => ApiErrorKind.unauthorized,
      403 => ApiErrorKind.forbidden,
      404 => ApiErrorKind.notFound,
      409 => ApiErrorKind.conflict,
      413 => ApiErrorKind.payloadTooLarge,
      415 => ApiErrorKind.unsupportedMediaType,
      422 => ApiErrorKind.validation,
      final code? when code >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.unknown,
    };

    return ApiException(kind: kind, statusCode: statusCode, detail: detail);
  }

  static String? _extractDetail(Object? data) {
    if (data is Map) {
      final rawDetail = data['detail'];
      if (rawDetail is String && rawDetail.trim().isNotEmpty) {
        return rawDetail.trim();
      }
      if (rawDetail is List && rawDetail.isNotEmpty) {
        final messages = rawDetail
            .whereType<Map<Object?, Object?>>()
            .map((item) => item['msg'])
            .whereType<String>()
            .toList(growable: false);
        if (messages.isNotEmpty) {
          return messages.join('; ');
        }
      }
    }
    return null;
  }
}

final Provider<AccessTokenReader> accessTokenReaderProvider =
    Provider<AccessTokenReader>((ref) {
      final config = ref.watch(appConfigProvider);
      return () {
        if (!config.hasSupabaseConfig) {
          return null;
        }
        try {
          return Supabase.instance.client.auth.currentSession?.accessToken;
        } on Object {
          return null;
        }
      };
    });

final Provider<ApiClient> apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final tokenReader = ref.watch(accessTokenReaderProvider);
  return ApiClient.fromConfig(config: config, tokenReader: tokenReader);
});
