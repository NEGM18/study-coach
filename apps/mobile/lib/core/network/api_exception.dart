import 'package:dio/dio.dart';

enum ApiErrorKind { timeout, connection, badResponse, cancelled, unknown }

class ApiException implements Exception {
  const new({
    required this.kind,
    required this.message,
    this.statusCode,
    this.data,
    this.cause,
  });

  factory fromDioException(DioException exception) {
    switch (exception.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException(
          kind: ApiErrorKind.timeout,
          message: exception.message ?? 'Request timed out.',
          cause: exception,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return ApiException(
          kind: ApiErrorKind.connection,
          message: exception.message ?? 'Unable to connect to the server.',
          cause: exception,
        );
      case DioExceptionType.badResponse:
        final statusCode = exception.response?.statusCode;
        final responseData = exception.response?.data;
        return ApiException(
          kind: ApiErrorKind.badResponse,
          statusCode: statusCode,
          data: responseData,
          message: _extractResponseMessage(
            responseData: responseData,
            statusCode: statusCode,
            fallback: exception.message,
          ),
          cause: exception,
        );
      case DioExceptionType.cancel:
        return ApiException(
          kind: ApiErrorKind.cancelled,
          message: exception.message ?? 'Request was cancelled.',
          cause: exception,
        );
      case DioExceptionType.unknown:
        return ApiException(
          kind: ApiErrorKind.unknown,
          message:
              exception.message ??
              exception.error?.toString() ??
              'An unexpected network error occurred.',
          cause: exception,
        );
    }
  }

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;
  final Object? data;
  final Object? cause;

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;
  bool get isServerError => statusCode != null && statusCode! >= 500;

  /// The fair-use limit this request ran into, or null for any other error.
  UsageLimit? get usageLimit => UsageLimit.fromResponse(statusCode, data);

  static String _extractResponseMessage({
    required Object? responseData,
    required int? statusCode,
    required String? fallback,
  }) {
    if (responseData is Map) {
      for (final key in const ['detail', 'message', 'error']) {
        final value = responseData[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    } else if (responseData is String && responseData.trim().isNotEmpty) {
      return responseData.trim();
    }
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }
    if (statusCode != null) {
      return 'Request failed with status code $statusCode.';
    }
    return 'Request failed.';
  }

  @override
  String toString() =>
      'ApiException(kind: $kind, statusCode: $statusCode, message: $message)';
}

/// A monthly fair-use limit the server refused a request over: HTTP 429 with
/// `code: usage_limit_reached`. [metric] is `lecture_minutes`,
/// `quiz_generations` or `coach_messages`.
class UsageLimit {
  const new({
    required this.metric,
    required this.used,
    required this.limit,
    this.resetsOn,
  });

  static UsageLimit? fromResponse(int? statusCode, Object? data) {
    if (statusCode != 429 || data is! Map) {
      return null;
    }
    if (data['code'] != 'usage_limit_reached') {
      return null;
    }
    final metric = data['metric'];
    if (metric is! String || metric.isEmpty) {
      return null;
    }
    return UsageLimit(
      metric: metric,
      used: (data['used'] as num?) ?? 0,
      limit: (data['limit'] as num?) ?? 0,
      resetsOn: DateTime.tryParse(data['resets_on'] as String? ?? ''),
    );
  }

  /// The limit behind [error], when it is an [ApiException] for one.
  static UsageLimit? of(Object error) =>
      error is ApiException ? error.usageLimit : null;

  final String metric;
  final num used;
  final num limit;

  /// The first day of the next period, in the server's time zone.
  final DateTime? resetsOn;
}
