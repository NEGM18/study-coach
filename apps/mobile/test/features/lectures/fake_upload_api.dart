import 'package:dio/dio.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/lectures/data/lecture_uploader.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';

ApiException apiError(int? status, {ApiErrorKind? kind}) => ApiException(
  kind:
      kind ??
      (status == null ? ApiErrorKind.connection : ApiErrorKind.badResponse),
  message: 'error $status',
  statusCode: status,
);

/// A server for resumable uploads that keeps parts in memory. Parts fail on
/// demand to act out a dropped connection.
class FakeUploadApi implements LectureUploadApi {
  new({this.partSize = 4, this.hasResumable = true});

  final int partSize;
  bool hasResumable;
  final Map<String, Map<int, List<int>>> parts =
      <String, Map<int, List<int>>>{};
  final Map<String, int> sizes = <String, int>{};
  final List<String> calls = <String>[];
  final List<String> cancelled = <String>[];

  /// Sending this part throws [failWith] once.
  int? failOnPart;
  Exception failWith = apiError(null);

  /// `state` answers with this error (e.g. 410 for an expired upload).
  ApiException? stateError;
  Exception? startError;
  Exception? wholeError;
  List<int>? wholeBytes;
  int _next = 0;

  @override
  Future<Json> start(UploadTask task) async {
    calls.add('start');
    if (!hasResumable) {
      throw apiError(404);
    }
    final error = startError;
    if (error != null) {
      throw error;
    }
    final id = 'up${_next++}';
    parts[id] = <int, List<int>>{};
    sizes[id] = task.totalBytes;
    return _state(id);
  }

  @override
  Future<Json> state(String uploadId) async {
    calls.add('state $uploadId');
    final error = stateError;
    if (error != null) {
      stateError = null;
      throw error;
    }
    return _state(uploadId);
  }

  Json _state(String id) {
    final size = sizes[id]!;
    final total = (size / partSize).ceil();
    final have = parts[id]!;
    return <String, Object?>{
      'upload_id': id,
      'part_size': partSize,
      'parts_total': total,
      'received_bytes': have.values.fold<int>(0, (sum, p) => sum + p.length),
      'missing_parts': <int>[
        for (var i = 0; i < total; i++)
          if (!have.containsKey(i)) i,
      ],
    };
  }

  @override
  Future<void> putPart(
    String uploadId,
    int index,
    List<int> bytes,
    String contentType, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  }) async {
    calls.add('put $index');
    if (cancelToken?.isCancelled ?? false) {
      throw apiError(null, kind: ApiErrorKind.cancelled);
    }
    onSent(bytes.length ~/ 2);
    if (failOnPart == index) {
      failOnPart = null;
      throw failWith;
    }
    onSent(bytes.length);
    parts[uploadId]![index] = List<int>.of(bytes);
  }

  @override
  Future<Json> complete(String uploadId, String title) async {
    calls.add('complete');
    final joined = <int>[
      for (var i = 0; i < parts[uploadId]!.length; i++) ...parts[uploadId]![i]!,
    ];
    wholeBytes = joined;
    return <String, Object?>{'lecture_id': 77, 'is_shared': false};
  }

  @override
  Future<void> cancel(String uploadId) async {
    cancelled.add(uploadId);
    parts.remove(uploadId);
  }

  @override
  Future<Json> uploadWhole(
    UploadTask task,
    List<int> bytes, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  }) async {
    calls.add('whole');
    onSent(bytes.length ~/ 3);
    final error = wholeError;
    if (error != null) {
      wholeError = null;
      throw error;
    }
    onSent(bytes.length);
    wholeBytes = bytes;
    return <String, Object?>{'lecture_id': 78};
  }
}

/// Keeps the upload record and file copies in memory.
class MemoryPendingUploadStore implements PendingUploadStore {
  final Map<String, List<int>> files = <String, List<int>>{};
  UploadTask? task;

  @override
  Future<String> saveFile(
    String localId,
    String extension,
    List<int> bytes,
  ) async {
    final path = '/support/pending_uploads/$localId.$extension';
    files[path] = List<int>.of(bytes);
    return path;
  }

  @override
  Future<List<int>> readFile(String path) async {
    final bytes = files[path];
    if (bytes == null) {
      throw StateError('no file at $path');
    }
    return bytes;
  }

  @override
  Future<void> deleteFile(String path) async => files.remove(path);

  @override
  Future<UploadTask?> loadTask() async => task;

  @override
  Future<void> saveTask(UploadTask task) async => this.task = task;

  @override
  Future<void> clearTask() async => task = null;
}
