import 'package:flutter/foundation.dart';

enum ApiErrorKind {
  network,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  payloadTooLarge,
  unsupportedMediaType,
  validation,
  server,
  unknown,
}

@immutable
class ApiException implements Exception {
  const ApiException({required this.kind, this.statusCode, this.detail});

  final ApiErrorKind kind;
  final int? statusCode;
  final String? detail;

  @override
  String toString() =>
      'ApiException(kind: $kind, statusCode: $statusCode, detail: $detail)';
}
