import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';

void main() {
  group('size limit', () {
    test('stops a little over 3 hours in, inside the 50 MB upload limit', () {
      expect(recordingMaxSeconds, 11875);
      const bytesAtLimit = recordingMaxSeconds * recordingBitRate ~/ 8;
      expect(bytesAtLimit, lessThan(recordingMaxBytes));
      // A usual 2-hour lecture fits.
      expect(recordingMaxSeconds, greaterThan(2 * 3600));
    });
  });

  group('levelFromDbfs', () {
    test('maps silence to 0 and full scale to 1', () {
      expect(levelFromDbfs(-160), 0);
      expect(levelFromDbfs(recordingSilenceDbfs), 0);
      expect(levelFromDbfs(0), 1);
      expect(levelFromDbfs(3), 1);
      expect(levelFromDbfs(-30), closeTo(0.5, 1e-9));
    });

    test('treats a missing reading as silence', () {
      expect(levelFromDbfs(double.nan), 0);
      expect(levelFromDbfs(double.negativeInfinity), 0);
    });
  });

  group('formatElapsed', () {
    test('shows minutes under an hour and hours after', () {
      expect(formatElapsed(Duration.zero), '0:00');
      expect(formatElapsed(const Duration(seconds: 65)), '1:05');
      expect(formatElapsed(const Duration(minutes: 59, seconds: 59)), '59:59');
      expect(
        formatElapsed(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
      expect(formatElapsed(const Duration(seconds: -4)), '0:00');
    });
  });

  group('file names', () {
    test('round-trip the course and start time', () {
      final at = DateTime(2026, 12, 3, 9, 5, 7);
      final name = recordingFileName(12, at);
      expect(name, 'c12_rec_20261203_090507.m4a');
      expect(parseRecordingFileName(name), (12, at));
    });

    test('ignore files the recorder did not name', () {
      expect(parseRecordingFileName('question_123.m4a'), isNull);
      expect(parseRecordingFileName('c12_rec_20261203_090507.mp3'), isNull);
      expect(parseRecordingFileName('ds_lec03_20261102.m4a'), isNull);
    });

    test('a saved recording reads its file name from the path', () {
      final saved = SavedRecording(
        path: '/data/docs/lecture_recordings/c1_rec_20261203_090507.m4a',
        courseId: 1,
        recordedAt: DateTime(2026, 12, 3),
        bytes: 10,
      );
      expect(saved.fileName, 'c1_rec_20261203_090507.m4a');
    });
  });

  group('RecordingClock', () {
    test('counts only time spent recording', () {
      final t0 = DateTime(2026, 12, 23, 10);
      final clock = RecordingClock()..start(t0);
      expect(clock.elapsed(t0.add(const Duration(minutes: 5))).inMinutes, 5);

      clock.pause(t0.add(const Duration(minutes: 5)));
      expect(clock.isRunning, isFalse);
      // Ten minutes paused don't count.
      expect(clock.elapsed(t0.add(const Duration(minutes: 15))).inMinutes, 5);

      clock.resume(t0.add(const Duration(minutes: 15)));
      expect(clock.elapsed(t0.add(const Duration(minutes: 20))).inMinutes, 10);
    });

    test('ignores a second pause or resume', () {
      final t0 = DateTime(2026, 12, 23, 10);
      final clock = RecordingClock()
        ..start(t0)
        ..resume(t0.add(const Duration(minutes: 1)))
        ..pause(t0.add(const Duration(minutes: 2)))
        ..pause(t0.add(const Duration(minutes: 9)));
      expect(clock.elapsed(t0.add(const Duration(hours: 1))).inMinutes, 2);
    });

    test('reads the wall clock, so time in the background still counts', () {
      final t0 = DateTime(2026, 12, 23, 10);
      final clock = RecordingClock()..start(t0);
      // No ticks for an hour while the screen was off.
      expect(clock.elapsed(t0.add(const Duration(hours: 1))).inHours, 1);
    });
  });
}
