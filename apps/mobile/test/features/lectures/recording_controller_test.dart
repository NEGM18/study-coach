import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';
import 'package:study_coach/features/lectures/presentation/recording_controller.dart';

import 'fake_lecture_recorder.dart';

const RecordingNotice _notice = RecordingNotice(
  channelName: 'Lecture recording',
  title: 'Recording your lecture',
  body: 'Open Study Coach to pause or stop.',
);

void main() {
  late FakeLectureRecorder recorder;
  late FakeRecordingStore store;
  late DateTime now;
  late ProviderContainer container;

  RecordingController controller() =>
      container.read(recordingControllerProvider.notifier);

  RecordingState state() => container.read(recordingControllerProvider);

  void advance(Duration by) {
    now = now.add(by);
    controller().tick();
  }

  setUp(() {
    recorder = FakeLectureRecorder();
    store = FakeRecordingStore();
    recorder.store = store;
    now = DateTime(2026, 12, 23, 9);
    container = ProviderContainer(
      overrides: [
        lectureRecorderProvider.overrideWithValue(recorder),
        recordingStoreProvider.overrideWithValue(store),
        recordingClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    // Keep the controller alive between reads.
    container.listen(recordingControllerProvider, (_, _) {});
  });

  test('records, pauses, resumes and saves the file for the course', () async {
    await controller().start(3, notice: _notice);
    expect(state().phase, RecordingPhase.recording);
    expect(state().courseId, 3);
    expect(recorder.notice, same(_notice));
    expect(
      recorder.startedPath,
      '/docs/lecture_recordings/c3_rec_20261223_090000.m4a',
    );

    advance(const Duration(minutes: 20));
    expect(state().elapsed, const Duration(minutes: 20));

    await controller().pause();
    expect(state().phase, RecordingPhase.paused);
    // The break doesn't count.
    advance(const Duration(minutes: 15));
    expect(state().elapsed, const Duration(minutes: 20));

    await controller().resume();
    advance(const Duration(minutes: 25));
    expect(state().elapsed, const Duration(minutes: 45));

    await controller().stop();
    expect(recorder.calls, <String>['start', 'pause', 'resume', 'stop']);
    expect(state().phase, RecordingPhase.saved);
    expect(state().elapsed, const Duration(minutes: 45));
    final saved = state().saved!;
    expect(saved.courseId, 3);
    expect(saved.bytes, 120000);
    expect(saved.recordedAt, DateTime(2026, 12, 23, 9));
    expect(saved.path, recorder.startedPath);

    final listed = await container.read(savedRecordingsProvider.future);
    expect(listed.single.path, saved.path);
  });

  test('says so when the microphone is not allowed', () async {
    recorder.isAllowed = false;
    await controller().start(1, notice: _notice);
    expect(state().phase, RecordingPhase.idle);
    expect(state().issue, RecordingIssue.noPermission);
    expect(recorder.calls, isEmpty);
  });

  test('says so when the recorder fails to start', () async {
    recorder.failsToStart = true;
    await controller().start(1, notice: _notice);
    expect(state().phase, RecordingPhase.idle);
    expect(state().issue, RecordingIssue.failed);
  });

  test(
    'a pause made by the phone, such as a call, shows as interrupted',
    () async {
      await controller().start(1, notice: _notice);
      advance(const Duration(minutes: 3));
      recorder.pausesOut.add(true);
      await Future<void>.delayed(Duration.zero);
      expect(state().phase, RecordingPhase.paused);
      expect(state().issue, RecordingIssue.interrupted);

      // Time on the call doesn't count; resuming clears the note.
      now = now.add(const Duration(minutes: 10));
      await controller().resume();
      expect(state().issue, RecordingIssue.none);
      advance(const Duration(minutes: 1));
      expect(state().elapsed, const Duration(minutes: 4));
    },
  );

  test('the level meter keeps the latest readings while recording', () async {
    await controller().start(1, notice: _notice);
    for (var i = 0; i < recordingLevelHistory + 5; i++) {
      recorder.levelsOut.add(-30);
    }
    recorder.levelsOut.add(0);
    await Future<void>.delayed(Duration.zero);
    expect(state().level, 1);
    expect(state().levels, hasLength(recordingLevelHistory));
    expect(state().levels.first, closeTo(0.5, 1e-9));

    await controller().pause();
    recorder.levelsOut.add(0);
    await Future<void>.delayed(Duration.zero);
    expect(state().level, 0);
  });

  test('warns near the size limit and stops by itself at it', () async {
    await controller().start(1, notice: _notice);
    advance(const Duration(seconds: recordingMaxSeconds - 11 * 60));
    expect(state().isNearLimit, isFalse);
    advance(const Duration(minutes: 2));
    expect(state().isNearLimit, isTrue);
    expect(state().secondsLeft, 9 * 60);

    advance(const Duration(minutes: 9));
    await Future<void>.delayed(Duration.zero);
    expect(state().phase, RecordingPhase.saved);
    expect(state().issue, RecordingIssue.reachedLimit);
    expect(store.files, hasLength(1));
  });

  test('discarding a running recording cancels it and keeps no file', () async {
    await controller().start(1, notice: _notice);
    store.files[recorder.startedPath!] = 500;
    await controller().discard();
    expect(recorder.calls.last, 'cancel');
    expect(store.files, isEmpty);
    expect(state().phase, RecordingPhase.idle);
  });

  test('discarding a saved recording deletes the file', () async {
    await controller().start(1, notice: _notice);
    advance(const Duration(minutes: 1));
    await controller().stop();
    expect(store.files, hasLength(1));
    await controller().discard();
    expect(store.files, isEmpty);
    expect(state().phase, RecordingPhase.idle);
  });

  test('an empty file counts as a failed recording', () async {
    recorder.bytesWritten = 0;
    await controller().start(1, notice: _notice);
    await controller().stop();
    expect(state().phase, RecordingPhase.idle);
    expect(state().issue, RecordingIssue.failed);
  });

  test('a second start while recording is ignored', () async {
    await controller().start(1, notice: _notice);
    await controller().start(2, notice: _notice);
    expect(recorder.calls, <String>['start']);
    expect(state().courseId, 1);
  });

  test(
    'reset keeps the file and returns to idle after it was handed on',
    () async {
      await controller().start(1, notice: _notice);
      await controller().stop();
      controller().reset();
      expect(state().phase, RecordingPhase.idle);
      expect(store.files, hasLength(1));
    },
  );
}
