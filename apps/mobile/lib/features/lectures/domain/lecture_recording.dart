/// Rules for a lecture recorded inside the app: file format, size limit,
/// file names and the running time. No Flutter or plugin code, so it can be
/// tested on its own.
library;

/// AAC in an .m4a file, 16 kHz mono at 32 kbit/s: the same format the coach
/// voice questions use, which the server already transcribes. At this rate a
/// lecture fills about 14 MB an hour.
const int recordingBitRate = 32000;
const int recordingSampleRate = 16000;
const String recordingContentType = 'audio/mp4';
const String recordingExtension = 'm4a';

/// The upload limit the server enforces for every lecture file.
const int recordingMaxBytes = 50 * 1000 * 1000;

/// Share of [recordingMaxBytes] the audio may use; the rest covers the file
/// header and the encoder running a little over its bitrate.
const double recordingHeadroom = 0.95;

/// Recording stops by itself here so the file still fits the upload limit:
/// 11 875 seconds, a little over 3 hours 17 minutes.
const int recordingMaxSeconds =
    (recordingMaxBytes * recordingHeadroom) ~/ (recordingBitRate ~/ 8);

/// The screen warns when this little time is left before [recordingMaxSeconds].
const int recordingWarnSecondsLeft = 10 * 60;

/// How many recent level readings the meter shows.
const int recordingLevelHistory = 40;

/// Quieter than this counts as silence on the level meter.
const double recordingSilenceDbfs = -60;

/// Where an in-app recording is.
enum RecordingPhase { idle, starting, recording, paused, saved }

/// Why the last recording step didn't go as planned.
enum RecordingIssue {
  none,

  /// The student didn't allow the microphone.
  noPermission,

  /// The recorder failed to start or to save.
  failed,

  /// The file reached the upload limit, so recording stopped and was saved.
  reachedLimit,

  /// The phone paused the recording, for example for a call.
  interrupted,
}

/// Turns a microphone reading in dBFS (0 is loudest) into 0..1 for the meter.
double levelFromDbfs(double dbfs) {
  if (dbfs.isNaN) {
    return 0;
  }
  return ((dbfs - recordingSilenceDbfs) / -recordingSilenceDbfs).clamp(0, 1);
}

/// `m:ss` under an hour, `h:mm:ss` after.
String formatElapsed(Duration elapsed) {
  final total = elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = (total % 60).toString().padLeft(2, '0');
  if (hours == 0) {
    return '$minutes:$seconds';
  }
  return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
}

String _two(int value) => value.toString().padLeft(2, '0');

/// `c<course>_rec_<yyyymmdd>_<hhmmss>.m4a`, after the repo's raw recording
/// names. The course id in the name lets a recording that wasn't sent yet be
/// offered again for the right course.
String recordingFileName(int courseId, DateTime at) =>
    'c${courseId}_rec_${at.year}${_two(at.month)}${_two(at.day)}_'
    '${_two(at.hour)}${_two(at.minute)}${_two(at.second)}.$recordingExtension';

final RegExp _namePattern = RegExp(
  r'^c(\d+)_rec_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})\.m4a$',
);

/// A recording kept on the phone until it is uploaded.
class SavedRecording {
  const new({
    required this.path,
    required this.courseId,
    required this.recordedAt,
    required this.bytes,
  });

  final String path;
  final int courseId;
  final DateTime recordedAt;
  final int bytes;

  String get fileName => path.split(RegExp(r'[/\\]')).last;
}

/// The course and time inside a name from [recordingFileName], or null for
/// any other file.
(int, DateTime)? parseRecordingFileName(String fileName) {
  final match = _namePattern.firstMatch(fileName);
  if (match == null) {
    return null;
  }
  final parts = <int>[for (var i = 1; i <= 7; i++) int.parse(match[i]!)];
  return (
    parts[0],
    DateTime(parts[1], parts[2], parts[3], parts[4], parts[5], parts[6]),
  );
}

/// Running time of a recording that can pause: only time spent recording
/// counts, and it is read from the clock, so it stays right after the app
/// spent a while in the background.
class RecordingClock {
  Duration _done = Duration.zero;
  DateTime? _since;

  bool get isRunning => _since != null;

  void start(DateTime now) {
    _done = Duration.zero;
    _since = now;
  }

  void pause(DateTime now) {
    final since = _since;
    if (since == null) {
      return;
    }
    _done += now.difference(since);
    _since = null;
  }

  void resume(DateTime now) {
    _since ??= now;
  }

  Duration elapsed(DateTime now) {
    final since = _since;
    return since == null ? _done : _done + now.difference(since);
  }
}
