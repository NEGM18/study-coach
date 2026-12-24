import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';

/// The upload calls of the API, so the uploader can be tested without it.
abstract interface class LectureUploadApi {
  Future<Json> start(UploadTask task);
  Future<Json> state(String uploadId);
  Future<void> putPart(
    String uploadId,
    int index,
    List<int> bytes,
    String contentType, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  });
  Future<Json> complete(String uploadId, String title);
  Future<void> cancel(String uploadId);

  /// The whole file in one request, for APIs without resumable uploads.
  Future<Json> uploadWhole(
    UploadTask task,
    List<int> bytes, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  });
}

class StudyCoachUploadApi implements LectureUploadApi {
  const new(this.api);

  final StudyCoachApi api;

  @override
  Future<Json> start(UploadTask task) => api.startLectureUpload(
    courseId: task.courseId,
    title: task.title,
    sourceType: task.sourceType,
    contentType: task.contentType,
    size: task.totalBytes,
  );

  @override
  Future<Json> state(String uploadId) => api.getLectureUpload(uploadId);

  @override
  Future<void> putPart(
    String uploadId,
    int index,
    List<int> bytes,
    String contentType, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  }) => api.putLectureUploadPart(
    uploadId: uploadId,
    index: index,
    bytes: bytes,
    contentType: contentType,
    onSendProgress: (sent, _) => onSent(sent),
    cancelToken: cancelToken,
  );

  @override
  Future<Json> complete(String uploadId, String title) =>
      api.completeLectureUpload(uploadId: uploadId, title: title);

  @override
  Future<void> cancel(String uploadId) => api.cancelLectureUpload(uploadId);

  @override
  Future<Json> uploadWhole(
    UploadTask task,
    List<int> bytes, {
    required void Function(int sent) onSent,
    CancelToken? cancelToken,
  }) => api.uploadLecture(
    courseId: task.courseId,
    title: task.title,
    sourceType: task.sourceType,
    bytes: bytes,
    contentType: task.contentType,
    onSendProgress: (sent, _) => onSent(sent),
    cancelToken: cancelToken,
  );
}

/// The connection dropped or the server was briefly down: try again later,
/// from the parts the server already has.
class UploadInterrupted implements Exception {
  const new(this.cause);
  final Object cause;
  @override
  String toString() => 'UploadInterrupted($cause)';
}

/// The student cancelled.
class UploadCancelled implements Exception {
  const new();
}

/// A fair-use limit stopped the upload (the server's 429 with its limit).
class UploadLimited implements Exception {
  const new(this.limit);
  final UsageLimit limit;
}

/// The server refused the file; trying again won't help.
class UploadRefused implements Exception {
  const new(this.statusCode, this.message);
  final int? statusCode;
  final String message;

  /// The upload calls answer 403 only when the student isn't in the course.
  bool get isMembershipMissing => statusCode == 403;
  @override
  String toString() => 'UploadRefused($statusCode, $message)';
}

/// Sends one lecture, in parts when the API supports it, and reports bytes
/// really sent. Stateless: everything it needs to resume is in [UploadTask].
class LectureUploader {
  const new(this.api);

  final LectureUploadApi api;

  /// Sends [bytes] for [task] and returns the API's lecture answer.
  ///
  /// [onUploadId] is called once the server has a resumable upload, so the
  /// caller can save it; [onProgress] with total bytes on the server so far;
  /// [onFinishing] when every byte is there and the server joins them.
  Future<Json> send(
    UploadTask task,
    List<int> bytes, {
    required void Function(String uploadId) onUploadId,
    required void Function(int sentBytes) onProgress,
    void Function()? onFinishing,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _send(
        task,
        bytes,
        onUploadId: onUploadId,
        onProgress: onProgress,
        onFinishing: onFinishing,
        cancelToken: cancelToken,
        mayRestart: true,
      );
    } on Object catch (error) {
      throw classifyUploadError(error);
    }
  }

  Future<Json> _send(
    UploadTask task,
    List<int> bytes, {
    required void Function(String uploadId) onUploadId,
    required void Function(int sentBytes) onProgress,
    required void Function()? onFinishing,
    required CancelToken? cancelToken,
    required bool mayRestart,
  }) async {
    var uploadId = task.uploadId;
    Json state;
    if (uploadId == null) {
      try {
        state = await api.start(task);
      } on Object catch (error) {
        if (!_hasNoResumableUploads(error)) {
          rethrow;
        }
        return await _sendWhole(
          task,
          bytes,
          onProgress,
          onFinishing,
          cancelToken,
        );
      }
      uploadId = state['upload_id']! as String;
      onUploadId(uploadId);
    } else {
      try {
        state = await api.state(uploadId);
      } on ApiException catch (error) {
        // The server forgot it (expired after a day): start a new one.
        if (mayRestart && (error.isNotFound || error.statusCode == 410)) {
          return await _send(
            _withoutUploadId(task),
            bytes,
            onUploadId: onUploadId,
            onProgress: onProgress,
            onFinishing: onFinishing,
            cancelToken: cancelToken,
            mayRestart: false,
          );
        }
        rethrow;
      }
    }
    await _sendMissingParts(uploadId, task, bytes, state, onProgress, () {
      if (cancelToken?.isCancelled ?? false) {
        throw const UploadCancelled();
      }
    }, cancelToken);
    onFinishing?.call();
    return await api.complete(uploadId, task.title);
  }

  Future<void> _sendMissingParts(
    String uploadId,
    UploadTask task,
    List<int> bytes,
    Json state,
    void Function(int sentBytes) onProgress,
    void Function() checkCancelled,
    CancelToken? cancelToken,
  ) async {
    final partSize = (state['part_size']! as num).toInt();
    final missing = <int>[
      for (final index in state['missing_parts']! as List<Object?>)
        (index! as num).toInt(),
    ];
    var onServer = (state['received_bytes'] as num?)?.toInt() ?? 0;
    onProgress(onServer);
    for (final index in missing) {
      checkCancelled();
      final start = index * partSize;
      final end = (start + partSize).clamp(0, bytes.length);
      final part = bytes.sublist(start, end);
      final before = onServer;
      await api.putPart(
        uploadId,
        index,
        part,
        task.contentType,
        onSent: (sent) => onProgress(before + sent.clamp(0, part.length)),
        cancelToken: cancelToken,
      );
      onServer = before + part.length;
      onProgress(onServer);
    }
  }

  Future<Json> _sendWhole(
    UploadTask task,
    List<int> bytes,
    void Function(int sentBytes) onProgress,
    void Function()? onFinishing,
    CancelToken? cancelToken,
  ) async {
    onProgress(0);
    final result = api.uploadWhole(
      task,
      bytes,
      onSent: (sent) {
        onProgress(sent);
        if (sent >= bytes.length) {
          onFinishing?.call();
        }
      },
      cancelToken: cancelToken,
    );
    return await result;
  }

  /// Old API builds answer 404 or 405, demo offline mode has no endpoint.
  static bool _hasNoResumableUploads(Object error) =>
      error is UnsupportedError ||
      (error is ApiException &&
          (error.statusCode == 404 || error.statusCode == 405));

  static UploadTask _withoutUploadId(UploadTask task) => UploadTask(
    localId: task.localId,
    courseId: task.courseId,
    title: task.title,
    sourceType: task.sourceType,
    contentType: task.contentType,
    fileName: task.fileName,
    filePath: task.filePath,
    totalBytes: task.totalBytes,
    recordingPath: task.recordingPath,
  );
}

/// Sorts an upload error into: cancelled, try again later, or refused.
Exception classifyUploadError(Object error) {
  if (error is UploadCancelled ||
      error is UploadInterrupted ||
      error is UploadLimited ||
      error is UploadRefused) {
    return error as Exception;
  }
  // Checked before the 429 retry below: a reached limit doesn't pass by itself.
  final limit = UsageLimit.of(error);
  if (limit != null) {
    return UploadLimited(limit);
  }
  if (error is TimeoutException || error is SocketException) {
    return UploadInterrupted(error);
  }
  if (error is ApiException) {
    final status = error.statusCode;
    return switch (error.kind) {
      ApiErrorKind.cancelled => const UploadCancelled(),
      ApiErrorKind.timeout ||
      ApiErrorKind.connection ||
      ApiErrorKind.unknown => UploadInterrupted(error),
      ApiErrorKind.badResponse
          when status == null ||
              status >= 500 ||
              status == 408 ||
              status == 429 =>
        UploadInterrupted(error),
      ApiErrorKind.badResponse => UploadRefused(status, error.message),
    };
  }
  return UploadRefused(null, error.toString());
}

/// Keeps the file and the upload's record on the phone until it's done, so
/// it survives a closed app.
abstract interface class PendingUploadStore {
  Future<String> saveFile(String localId, String extension, List<int> bytes);
  Future<List<int>> readFile(String path);
  Future<void> deleteFile(String path);
  Future<UploadTask?> loadTask();
  Future<void> saveTask(UploadTask task);
  Future<void> clearTask();
}

class DevicePendingUploadStore implements PendingUploadStore {
  static const String _taskKey = 'pending_lecture_upload';

  Future<Directory> _folder() async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/pending_uploads');
    if (!folder.existsSync()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  @override
  Future<String> saveFile(
    String localId,
    String extension,
    List<int> bytes,
  ) async {
    final folder = await _folder();
    final file = File('${folder.path}/$localId.$extension');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<List<int>> readFile(String path) => File(path).readAsBytes();

  @override
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  @override
  Future<UploadTask?> loadTask() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_taskKey);
    if (raw == null) {
      return null;
    }
    try {
      return UploadTask.fromJson(
        Map<String, Object?>.from(jsonDecode(raw) as Map),
      );
    } on Object {
      await prefs.remove(_taskKey);
      return null;
    }
  }

  @override
  Future<void> saveTask(UploadTask task) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_taskKey, jsonEncode(task.toJson()));
  }

  @override
  Future<void> clearTask() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_taskKey);
  }
}

final lectureUploaderProvider = Provider<LectureUploader>(
  (ref) =>
      LectureUploader(StudyCoachUploadApi(ref.watch(studyCoachApiProvider))),
);

final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => DevicePendingUploadStore(),
);
