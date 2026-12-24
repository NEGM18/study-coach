import 'dart:async';
import 'dart:developer' as developer;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/api_exception.dart' show UsageLimit;
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/network/study_coach_api.dart' show Json;
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/data/lecture_uploader.dart';
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';

/// The clock for upload ids; tests swap it.
final uploadClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Sends a lecture and keeps sending it when the student leaves the upload
/// screen. Lives for the whole app session. When the connection drops it
/// waits and goes on from the last part the server has; when the app was
/// closed mid-way it picks the upload up on the next start.
class UploadController extends Notifier<UploadTask?> {
  CancelToken? _cancelToken;
  Timer? _retryTimer;
  List<int>? _bytes;
  bool _isRunning = false;
  int _lastShownPercent = -1;
  DateTime? _speedFrom;
  int _speedFromBytes = 0;

  DateTime _now() => ref.read(uploadClockProvider)();

  LectureUploader get _uploader => ref.read(lectureUploaderProvider);

  PendingUploadStore get _store => ref.read(pendingUploadStoreProvider);

  @override
  UploadTask? build() {
    ref.onDispose(() {
      _retryTimer?.cancel();
      _cancelToken?.cancel();
    });
    // The moment the server answers again, a dropped upload goes on. The
    // app also calls [retryNow] when it comes back to the screen.
    ref.listen<NetworkStatus>(connectivityProvider, (previous, next) {
      if (next == NetworkStatus.online && previous != next) {
        retryNow();
      }
    });
    scheduleMicrotask(() => unawaited(_restore()));
    return null;
  }

  /// Starts sending a lecture. Ignored while another one is being sent.
  Future<void> start({
    required int courseId,
    required String title,
    required String sourceType,
    required String contentType,
    required String fileName,
    required List<int> bytes,
    String? recordingPath,
  }) async {
    if (state?.phase.isActive ?? false) {
      return;
    }
    final localId =
        'u${ref.read(uploadClockProvider)().microsecondsSinceEpoch}';
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'bin';
    // A recording is already a file on the phone; a picked file is copied so
    // the upload can resume after the app was closed.
    var filePath = recordingPath;
    if (filePath == null) {
      try {
        filePath = await _store.saveFile(localId, extension, bytes);
      } on Object catch (error) {
        developer.log('No local copy for resuming: $error', name: 'upload');
        filePath = '';
      }
    }
    _bytes = bytes;
    _lastShownPercent = -1;
    state = UploadTask(
      localId: localId,
      courseId: courseId,
      title: title,
      sourceType: sourceType,
      contentType: contentType,
      fileName: fileName,
      filePath: filePath,
      totalBytes: bytes.length,
      recordingPath: recordingPath,
    );
    await _save();
    await _run();
  }

  /// Tries a waiting upload now instead of after its wait, e.g. once the
  /// phone is back online.
  void retryNow() {
    final task = state;
    if (task == null || task.phase != UploadPhase.waitingForNetwork) {
      return;
    }
    _retryTimer?.cancel();
    unawaited(_run());
  }

  /// Stops the upload and drops what the server got so far.
  Future<void> cancel() async {
    final task = state;
    if (task == null || !task.phase.isActive) {
      return;
    }
    _retryTimer?.cancel();
    _cancelToken?.cancel();
    state = task.copyWith(phase: UploadPhase.cancelled);
    final uploadId = task.uploadId;
    if (uploadId != null) {
      unawaited(
        _uploader.api.cancel(uploadId).catchError((Object error) {
          // The server sweeps abandoned parts after a day anyway.
          developer.log('Cancel not sent: $error', name: 'upload');
        }),
      );
    }
    await _forget(task, keepRecording: true);
  }

  /// Clears a finished, failed or cancelled upload from the screen.
  void dismiss() {
    if (state?.phase.isActive ?? false) {
      return;
    }
    state = null;
  }

  Future<void> _restore() async {
    if (state != null) {
      return;
    }
    final saved = await _store.loadTask();
    if (saved == null || state != null) {
      return;
    }
    if (saved.filePath.isEmpty) {
      await _store.clearTask();
      return;
    }
    state = saved;
    await _run();
  }

  Future<void> _run() async {
    final task = state;
    if (_isRunning || task == null) {
      return;
    }
    _isRunning = true;
    _cancelToken = CancelToken();
    _speedFrom = null;
    state = task.copyWith(phase: UploadPhase.sending);
    try {
      final bytes = _bytes ??= await _store.readFile(task.filePath);
      final result = await _uploader.send(
        task,
        bytes,
        onUploadId: _onUploadId,
        onProgress: _onProgress,
        onFinishing: () => _setPhase(UploadPhase.finishing),
        cancelToken: _cancelToken,
      );
      await _finish(result);
    } on UploadInterrupted catch (error) {
      _waitAndRetry(error);
    } on UploadCancelled {
      // cancel() already updated the state.
    } on UploadLimited catch (error) {
      _fail(limit: error.limit);
    } on UploadRefused catch (error) {
      developer.log('Upload refused: $error', name: 'upload');
      _fail(isMembershipMissing: error.isMembershipMissing);
    } on Object catch (error) {
      // The saved copy is gone (e.g. the OS cleared it): nothing to resume.
      developer.log('Upload could not go on: $error', name: 'upload');
      _fail();
    } finally {
      _isRunning = false;
    }
  }

  void _onUploadId(String uploadId) {
    final task = state;
    if (task == null) {
      return;
    }
    state = task.copyWith(uploadId: uploadId);
    unawaited(_save());
  }

  void _onProgress(int sentBytes) {
    final task = state;
    if (task == null || task.phase == UploadPhase.cancelled) {
      return;
    }
    final percent = task.totalBytes == 0
        ? 100
        : (sentBytes * 100) ~/ task.totalBytes;
    // Redraw once per percent, not for every network chunk.
    if (percent == _lastShownPercent && task.phase == UploadPhase.sending) {
      return;
    }
    _lastShownPercent = percent;
    state = task.copyWith(
      sentBytes: sentBytes,
      phase: UploadPhase.sending,
      retries: 0,
      bytesPerSecond: _speed(sentBytes),
    );
  }

  /// Bytes per second since this try started, once it ran a moment.
  double? _speed(int sentBytes) {
    final now = _now();
    final from = _speedFrom;
    if (from == null) {
      _speedFrom = now;
      _speedFromBytes = sentBytes;
      return null;
    }
    final seconds = now.difference(from).inMilliseconds / 1000;
    if (seconds < 1) {
      return null;
    }
    return (sentBytes - _speedFromBytes) / seconds;
  }

  void _setPhase(UploadPhase phase) {
    final task = state;
    if (task != null && task.phase.isActive) {
      state = task.copyWith(phase: phase, sentBytes: task.totalBytes);
    }
  }

  Future<void> _finish(Json result) async {
    final task = state;
    if (task == null || task.phase == UploadPhase.cancelled) {
      return;
    }
    state = task.copyWith(
      phase: UploadPhase.done,
      sentBytes: task.totalBytes,
      lectureId: (result['lecture_id'] as num?)?.toInt(),
      outcome: UploadOutcome.fromResponse(result),
    );
    ref.invalidate(lecturesProvider(task.courseId));
    await _forget(task, keepRecording: false);
  }

  void _waitAndRetry(UploadInterrupted error) {
    final task = state;
    if (task == null || task.phase == UploadPhase.cancelled) {
      return;
    }
    developer.log('Upload paused, will retry: ${error.cause}', name: 'upload');
    final retries = task.retries + 1;
    state = task.copyWith(
      phase: UploadPhase.waitingForNetwork,
      retries: retries,
    );
    unawaited(_save());
    _retryTimer?.cancel();
    _retryTimer = Timer(retryDelay(retries), () => unawaited(_run()));
  }

  void _fail({UsageLimit? limit, bool isMembershipMissing = false}) {
    final task = state;
    if (task == null || task.phase == UploadPhase.cancelled) {
      return;
    }
    state = task.copyWith(
      phase: limit == null ? UploadPhase.failed : UploadPhase.limited,
      limit: limit,
      isMembershipMissing: isMembershipMissing,
    );
    // A recording stays on the phone so the student can send it again.
    unawaited(_forget(task, keepRecording: true));
  }

  /// Drops the saved record and the local copy; the recording too once the
  /// server has it.
  Future<void> _forget(UploadTask task, {required bool keepRecording}) async {
    _bytes = null;
    await _store.clearTask();
    final recordingPath = task.recordingPath;
    try {
      if (recordingPath == null) {
        if (task.filePath.isNotEmpty) {
          await _store.deleteFile(task.filePath);
        }
      } else if (!keepRecording) {
        await ref.read(recordingStoreProvider).delete(recordingPath);
        ref.invalidate(savedRecordingsProvider);
      }
    } on Object catch (error) {
      developer.log('Cleanup after upload: $error', name: 'upload');
    }
  }

  Future<void> _save() async {
    final task = state;
    if (task == null || task.filePath.isEmpty) {
      return;
    }
    try {
      await _store.saveTask(task);
    } on Object catch (error) {
      developer.log('Upload not saved for resuming: $error', name: 'upload');
    }
  }
}

final uploadControllerProvider =
    NotifierProvider<UploadController, UploadTask?>(UploadController.new);
