import 'dart:async';

import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';

/// Records nothing; lets a test drive levels, system pauses and failures.
class FakeLectureRecorder implements LectureRecorder {
  bool isAllowed = true;
  bool failsToStart = false;
  String? startedPath;
  RecordingNotice? notice;
  final List<String> calls = <String>[];
  final StreamController<double> levelsOut =
      StreamController<double>.broadcast();
  final StreamController<bool> pausesOut = StreamController<bool>.broadcast();

  /// Bytes "written" to the file; [stop] saves this many into the store.
  int bytesWritten = 120000;
  FakeRecordingStore? store;

  @override
  Future<bool> hasPermission() async => isAllowed;

  @override
  Future<void> start(String path, {required RecordingNotice notice}) async {
    calls.add('start');
    if (failsToStart) {
      throw StateError('mic busy');
    }
    startedPath = path;
    this.notice = notice;
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<String?> stop() async {
    calls.add('stop');
    final path = startedPath;
    if (path != null) {
      store?.files[path] = bytesWritten;
    }
    return path;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    startedPath = null;
  }

  @override
  Stream<double> levels() => levelsOut.stream;

  @override
  Stream<bool> pauses() => pausesOut.stream;

  @override
  Future<void> dispose() async {
    await levelsOut.close();
    await pausesOut.close();
  }
}

/// Files kept in memory: path -> size.
class FakeRecordingStore implements RecordingStore {
  final Map<String, int> files = <String, int>{};

  @override
  Future<String> newPath(int courseId, DateTime at) async =>
      '/docs/lecture_recordings/${recordingFileName(courseId, at)}';

  @override
  Future<List<SavedRecording>> list() async {
    final saved = <SavedRecording>[
      for (final entry in files.entries)
        if (parseRecordingFileName(entry.key.split('/').last) case (
          final courseId,
          final at,
        ))
          SavedRecording(
            path: entry.key,
            courseId: courseId,
            recordedAt: at,
            bytes: entry.value,
          ),
    ]..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return saved;
  }

  @override
  Future<int> sizeOf(String path) async => files[path] ?? 0;

  @override
  Future<List<int>> read(String path) async =>
      List<int>.filled(files[path] ?? 0, 7);

  @override
  Future<void> delete(String path) async => files.remove(path);
}
