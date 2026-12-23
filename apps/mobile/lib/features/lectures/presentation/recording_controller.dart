import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';

class RecordingState {
  const new({
    this.phase = RecordingPhase.idle,
    this.issue = RecordingIssue.none,
    this.courseId,
    this.elapsed = Duration.zero,
    this.level = 0,
    this.levels = const <double>[],
    this.saved,
  });

  final RecordingPhase phase;
  final RecordingIssue issue;

  /// The course the recording belongs to, set when it starts.
  final int? courseId;

  /// Time spent recording, pauses left out.
  final Duration elapsed;

  /// Latest microphone level, 0..1.
  final double level;

  /// The last [recordingLevelHistory] levels, oldest first, for the meter.
  final List<double> levels;

  /// The finished file, once [phase] is [RecordingPhase.saved].
  final SavedRecording? saved;

  bool get isActive =>
      phase == RecordingPhase.recording || phase == RecordingPhase.paused;

  int get secondsLeft => recordingMaxSeconds - elapsed.inSeconds;

  bool get isNearLimit => isActive && secondsLeft <= recordingWarnSecondsLeft;

  RecordingState copyWith({
    RecordingPhase? phase,
    RecordingIssue? issue,
    int? courseId,
    Duration? elapsed,
    double? level,
    List<double>? levels,
    SavedRecording? saved,
  }) => RecordingState(
    phase: phase ?? this.phase,
    issue: issue ?? this.issue,
    courseId: courseId ?? this.courseId,
    elapsed: elapsed ?? this.elapsed,
    level: level ?? this.level,
    levels: levels ?? this.levels,
    saved: saved ?? this.saved,
  );
}

/// The clock the controller reads; tests swap it for a fake one.
final recordingClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Records a lecture in the app: start, pause, resume, stop. Lives for the
/// whole app session, so leaving the record screen doesn't stop a recording.
/// The saved file is uploaded later through the normal upload screen.
class RecordingController extends Notifier<RecordingState> {
  final RecordingClock _clock = RecordingClock();
  Timer? _ticker;
  StreamSubscription<double>? _levels;
  StreamSubscription<bool>? _pauses;
  String? _path;

  LectureRecorder get _recorder => ref.read(lectureRecorderProvider);

  RecordingStore get _store => ref.read(recordingStoreProvider);

  DateTime _now() => ref.read(recordingClockProvider)();

  @override
  RecordingState build() {
    ref.onDispose(_stopListening);
    return const RecordingState();
  }

  Future<void> start(int courseId, {required RecordingNotice notice}) async {
    if (state.phase != RecordingPhase.idle &&
        state.phase != RecordingPhase.saved) {
      return;
    }
    state = RecordingState(phase: RecordingPhase.starting, courseId: courseId);
    if (!await _recorder.hasPermission()) {
      state = const RecordingState(issue: RecordingIssue.noPermission);
      return;
    }
    final startedAt = _now();
    try {
      final path = await _store.newPath(courseId, startedAt);
      await _recorder.start(path, notice: notice);
      _path = path;
    } on Object catch (error) {
      developer.log('Recording did not start: $error', name: 'recording');
      state = const RecordingState(issue: RecordingIssue.failed);
      return;
    }
    _clock.start(_now());
    _listen();
    state = state.copyWith(phase: RecordingPhase.recording);
  }

  Future<void> pause() async {
    if (state.phase != RecordingPhase.recording) {
      return;
    }
    await _recorder.pause();
    _markPaused(RecordingIssue.none);
  }

  Future<void> resume() async {
    if (state.phase != RecordingPhase.paused) {
      return;
    }
    await _recorder.resume();
    _clock.resume(_now());
    state = state.copyWith(
      phase: RecordingPhase.recording,
      issue: RecordingIssue.none,
    );
  }

  /// Finishes the file and keeps it on the phone until it is uploaded.
  Future<void> stop({RecordingIssue issue = RecordingIssue.none}) async {
    if (!state.isActive) {
      return;
    }
    _clock.pause(_now());
    _stopListening();
    final courseId = state.courseId;
    final startedPath = _path;
    _path = null;
    String? path;
    try {
      path = await _recorder.stop() ?? startedPath;
    } on Object catch (error) {
      developer.log('Recording did not save: $error', name: 'recording');
    }
    final bytes = path == null ? 0 : await _store.sizeOf(path);
    if (path == null || courseId == null || bytes == 0) {
      state = const RecordingState(issue: RecordingIssue.failed);
      ref.invalidate(savedRecordingsProvider);
      return;
    }
    final recordedAt = parseRecordingFileName(_fileName(path))?.$2 ?? _now();
    state = RecordingState(
      phase: RecordingPhase.saved,
      issue: issue,
      courseId: courseId,
      elapsed: _clock.elapsed(_now()),
      saved: SavedRecording(
        path: path,
        courseId: courseId,
        recordedAt: recordedAt,
        bytes: bytes,
      ),
    );
    ref.invalidate(savedRecordingsProvider);
  }

  /// Throws the recording away, running or saved.
  Future<void> discard() async {
    if (state.isActive) {
      _stopListening();
      final path = _path;
      _path = null;
      await _recorder.cancel();
      if (path != null) {
        await _store.delete(path);
      }
    } else if (state.saved case final saved?) {
      await _store.delete(saved.path);
    }
    state = const RecordingState();
    ref.invalidate(savedRecordingsProvider);
  }

  /// Back to the start once the saved file was handed to the upload screen.
  void reset() {
    if (!state.isActive) {
      state = const RecordingState();
    }
  }

  /// Moves the timer on and stops at the size limit. Runs twice a second.
  @visibleForTesting
  void tick() {
    if (!state.isActive) {
      return;
    }
    final elapsed = _clock.elapsed(_now());
    state = state.copyWith(elapsed: elapsed);
    if (elapsed.inSeconds >= recordingMaxSeconds) {
      unawaited(stop(issue: RecordingIssue.reachedLimit));
    }
  }

  void _markPaused(RecordingIssue issue) {
    _clock.pause(_now());
    state = state.copyWith(
      phase: RecordingPhase.paused,
      issue: issue,
      elapsed: _clock.elapsed(_now()),
      level: 0,
    );
  }

  void _onLevel(double dbfs) {
    if (state.phase != RecordingPhase.recording) {
      return;
    }
    final level = levelFromDbfs(dbfs);
    final history = <double>[...state.levels, level];
    final start = history.length > recordingLevelHistory
        ? history.length - recordingLevelHistory
        : 0;
    state = state.copyWith(level: level, levels: history.sublist(start));
  }

  void _onPause(bool isPaused) {
    // Only a pause the phone made itself, such as for a call, lands here
    // while the controller still thinks it is recording.
    if (isPaused && state.phase == RecordingPhase.recording) {
      _markPaused(RecordingIssue.interrupted);
    }
  }

  void _listen() {
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => tick());
    _levels = _recorder.levels().listen(_onLevel, onError: (Object _) {});
    _pauses = _recorder.pauses().listen(_onPause, onError: (Object _) {});
  }

  void _stopListening() {
    _ticker?.cancel();
    _ticker = null;
    unawaited(_levels?.cancel());
    _levels = null;
    unawaited(_pauses?.cancel());
    _pauses = null;
  }

  static String _fileName(String path) => path.split(RegExp(r'[/\\]')).last;
}

final recordingControllerProvider =
    NotifierProvider<RecordingController, RecordingState>(
      RecordingController.new,
    );
