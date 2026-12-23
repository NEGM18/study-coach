import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';

/// Records a whole lecture to a file, with pause and resume.
abstract interface class LectureRecorder {
  Future<bool> hasPermission();

  /// Starts writing to [path]. [notice] is the text Android shows in the
  /// notification that keeps the recording going with the screen off.
  Future<void> start(String path, {required RecordingNotice notice});

  Future<void> pause();

  Future<void> resume();

  /// Finishes the file and returns its path, or null when nothing was saved.
  Future<String?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();

  /// Microphone level in dBFS (0 is loudest) a few times a second.
  Stream<double> levels();

  /// True when the recording is paused, false when it runs, including
  /// pauses the phone makes itself, such as for a call.
  Stream<bool> pauses();

  Future<void> dispose();
}

/// What the screen-off notification says, in the student's language.
class RecordingNotice {
  const new({
    required this.channelName,
    required this.title,
    required this.body,
  });

  final String channelName;
  final String title;
  final String body;
}

/// The `record` package for audio, plus the screen-off support:
/// - Android: a foreground service with the microphone type
///   (`LectureRecordingService.kt`), started before the mic opens.
/// - iOS: `UIBackgroundModes` audio in Info.plist keeps the session alive.
class DeviceLectureRecorder implements LectureRecorder {
  static const MethodChannel _service = MethodChannel(
    'study_coach/lecture_recording',
  );

  final AudioRecorder _recorder = AudioRecorder();

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start(String path, {required RecordingNotice notice}) async {
    if (_isAndroid) {
      try {
        await _service.invokeMethod<bool>('start', <String, String>{
          'channel': notice.channelName,
          'title': notice.title,
          'body': notice.body,
        });
      } on PlatformException catch (error) {
        // Still record; it only stops if the screen goes off.
        developer.log(
          'Screen-off recording service did not start: ${error.message}',
          name: 'lecture_recorder',
        );
      }
    }
    try {
      await _recorder.start(
        const RecordConfig(
          bitRate: recordingBitRate,
          sampleRate: recordingSampleRate,
          numChannels: 1,
          // audioInterruption stays at its default, pause: a call pauses the
          // lecture and the student resumes it by hand.
        ),
        path: path,
      );
    } on Object {
      await _stopService();
      rethrow;
    }
  }

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<String?> stop() async {
    try {
      return await _recorder.stop();
    } finally {
      await _stopService();
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      await _stopService();
    }
  }

  @override
  Stream<double> levels() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 150))
      .map((amplitude) => amplitude.current);

  @override
  Stream<bool> pauses() =>
      _recorder.onStateChanged().map((state) => state == RecordState.pause);

  @override
  Future<void> dispose() async {
    await _stopService();
    await _recorder.dispose();
  }

  Future<void> _stopService() async {
    if (!_isAndroid) {
      return;
    }
    try {
      await _service.invokeMethod<bool>('stop');
    } on PlatformException catch (error) {
      developer.log(
        'Screen-off recording service did not stop: ${error.message}',
        name: 'lecture_recorder',
      );
    }
  }
}

/// Recordings on the phone that haven't been uploaded yet.
abstract interface class RecordingStore {
  /// A new file path for a recording of [courseId] started at [at].
  Future<String> newPath(int courseId, DateTime at);

  /// Saved recordings, newest first.
  Future<List<SavedRecording>> list();

  Future<int> sizeOf(String path);

  Future<List<int>> read(String path);

  Future<void> delete(String path);
}

/// Keeps recordings in the app's documents folder, so they survive a failed
/// upload, a closed app and a restart, and the OS doesn't clear them like it
/// can clear the temporary folder.
class DeviceRecordingStore implements RecordingStore {
  Future<Directory> _folder() async {
    final documents = await getApplicationDocumentsDirectory();
    final folder = Directory('${documents.path}/lecture_recordings');
    if (!folder.existsSync()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  @override
  Future<String> newPath(int courseId, DateTime at) async {
    final folder = await _folder();
    return '${folder.path}/${recordingFileName(courseId, at)}';
  }

  @override
  Future<List<SavedRecording>> list() async {
    final folder = await _folder();
    final saved = <SavedRecording>[];
    await for (final entity in folder.list()) {
      if (entity is! File) {
        continue;
      }
      final parsed = parseRecordingFileName(entity.uri.pathSegments.last);
      if (parsed == null) {
        continue;
      }
      final bytes = await entity.length();
      if (bytes == 0) {
        continue;
      }
      saved.add(
        SavedRecording(
          path: entity.path,
          courseId: parsed.$1,
          recordedAt: parsed.$2,
          bytes: bytes,
        ),
      );
    }
    saved.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return saved;
  }

  @override
  Future<int> sizeOf(String path) async {
    final file = File(path);
    return file.existsSync() ? await file.length() : 0;
  }

  @override
  Future<List<int>> read(String path) => File(path).readAsBytes();

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }
}

final lectureRecorderProvider = Provider<LectureRecorder>((ref) {
  final recorder = DeviceLectureRecorder();
  ref.onDispose(() => unawaited(recorder.dispose()));
  return recorder;
});

final recordingStoreProvider = Provider<RecordingStore>(
  (ref) => DeviceRecordingStore(),
);

/// Recordings waiting to be uploaded; refresh after saving or sending one.
final savedRecordingsProvider = FutureProvider<List<SavedRecording>>(
  (ref) => ref.watch(recordingStoreProvider).list(),
);
