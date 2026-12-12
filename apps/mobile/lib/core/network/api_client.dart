import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';

typedef Json = Map<String, dynamic>;

final apiProvider = Provider<ApiClient>(
  (ref) => throw StateError('Missing API client'),
);

class ApiException implements Exception {
  const new({this.status, this.network = false});
  final int? status;
  final bool network;
}

class ApiClient {
  new(
    String origin,
    String? Function() token, {
    HttpClientAdapter? adapter,
    void Function()? unauthorized,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: AppConfig.apiRoot(origin),
           connectTimeout: const Duration(seconds: 15),
           receiveTimeout: const Duration(seconds: 30),
           sendTimeout: const Duration(minutes: 4),
           followRedirects: false,
           listFormat: ListFormat.multi,
         ),
       ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final jwt = token();
          if (jwt != null) options.headers['Authorization'] = 'Bearer $jwt';
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 &&
              error.requestOptions.headers['Authorization'] ==
                  'Bearer ${token()}') {
            unauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }
  final Dio _dio;
  void close() => _dio.close(force: true);

  Future<Object?> _request(Future<Response<Object?>> Function() call) async {
    try {
      return (await call()).data;
    } on DioException catch (e) {
      throw ApiException(
        status: e.response?.statusCode,
        network: switch (e.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.connectionError ||
          DioExceptionType.receiveTimeout ||
          DioExceptionType.sendTimeout => true,
          _ => false,
        },
      );
    }
  }

  Future<List<T>> list<T>(
    String path,
    T Function(Json) decode, {
    Json? query,
  }) async {
    final rows = await _request(
      () => _dio.get<Object?>(path, queryParameters: query),
    );
    return (rows! as List<dynamic>).cast<Json>().map(decode).toList();
  }

  Future<Json> get(String path, {Json? query}) async =>
      (await _request(() => _dio.get<Object?>(path, queryParameters: query)))!
          as Json;
  Future<Json> post(String path, Json body) async =>
      (await _request(() => _dio.post<Object?>(path, data: body)))! as Json;
  Future<int> upload({
    required Stream<List<int>> bytes,
    required int length,
    required String mime,
    required Json query,
    required void Function(int, int) progress,
    required CancelToken cancel,
  }) async {
    final row = await _request(
      () => _dio.post<Object?>(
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
    return (row! as Json)['lecture_id'] as int;
  }
}
