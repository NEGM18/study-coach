/// One lecture upload as the app tracks it: what is being sent, how far it
/// got and what happened. Saved on the phone so an upload that a dropped
/// connection or a closed app stopped picks up where it left off.
library;

import 'package:study_coach/core/network/api_exception.dart' show UsageLimit;
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';

enum UploadPhase {
  /// Sending bytes now.
  sending,

  /// The connection dropped; it continues by itself when it's back.
  waitingForNetwork,

  /// All bytes are on the server; it is joining them and queueing the lecture.
  finishing,

  done,

  /// The server refused the file (wrong type, too big, not a member...).
  failed,

  /// A fair-use limit stopped it; [UploadTask.limit] says which.
  limited,

  cancelled;

  bool get isActive =>
      this == UploadPhase.sending ||
      this == UploadPhase.waitingForNetwork ||
      this == UploadPhase.finishing;
}

class UploadTask {
  const new({
    required this.localId,
    required this.courseId,
    required this.title,
    required this.sourceType,
    required this.contentType,
    required this.fileName,
    required this.filePath,
    required this.totalBytes,
    this.sentBytes = 0,
    this.phase = UploadPhase.sending,
    this.uploadId,
    this.recordingPath,
    this.lectureId,
    this.outcome,
    this.retries = 0,
    this.bytesPerSecond,
    this.limit,
    this.isMembershipMissing = false,
  });

  factory fromJson(Map<String, Object?> json) => UploadTask(
    localId: json['local_id']! as String,
    courseId: (json['course_id']! as num).toInt(),
    title: json['title']! as String,
    sourceType: json['source_type']! as String,
    contentType: json['content_type']! as String,
    fileName: json['file_name']! as String,
    filePath: json['file_path']! as String,
    totalBytes: (json['total_bytes']! as num).toInt(),
    sentBytes: (json['sent_bytes'] as num?)?.toInt() ?? 0,
    // A saved task was cut off mid-way: it waits to be resumed.
    phase: UploadPhase.waitingForNetwork,
    uploadId: json['upload_id'] as String?,
    recordingPath: json['recording_path'] as String?,
  );

  /// The app's own id for this upload (also names the saved copy).
  final String localId;
  final int courseId;
  final String title;
  final String sourceType;
  final String contentType;
  final String fileName;

  /// Where the bytes are kept on the phone until the upload is done.
  final String filePath;
  final int totalBytes;
  final int sentBytes;
  final UploadPhase phase;

  /// The server's resumable upload, once started. Null for one-shot uploads.
  final String? uploadId;

  /// Set for a lecture recorded in the app; that file is [filePath] too and
  /// is deleted once the upload succeeds.
  final String? recordingPath;
  final int? lectureId;
  final UploadOutcome? outcome;

  /// Failed tries in a row, for the wait before the next one.
  final int retries;

  /// Measured send speed while sending, for the time left. Not saved.
  final double? bytesPerSecond;

  /// The fair-use limit that stopped the upload, in [UploadPhase.limited].
  final UsageLimit? limit;

  /// In [UploadPhase.failed]: the server refused because the student hasn't
  /// joined the course, not because of the file.
  final bool isMembershipMissing;

  /// About how long the rest takes at the measured speed, or null.
  Duration? get timeLeft {
    final speed = bytesPerSecond;
    if (speed == null || speed <= 0 || phase != UploadPhase.sending) {
      return null;
    }
    final seconds = ((totalBytes - sentBytes) / speed).ceil();
    return Duration(seconds: seconds < 1 ? 1 : seconds);
  }

  /// 0 to 1, from bytes really sent.
  double get progress =>
      totalBytes == 0 ? 0 : (sentBytes / totalBytes).clamp(0, 1).toDouble();

  UploadTask copyWith({
    int? sentBytes,
    UploadPhase? phase,
    String? uploadId,
    int? lectureId,
    UploadOutcome? outcome,
    int? retries,
    double? bytesPerSecond,
    UsageLimit? limit,
    bool? isMembershipMissing,
  }) => UploadTask(
    localId: localId,
    courseId: courseId,
    title: title,
    sourceType: sourceType,
    contentType: contentType,
    fileName: fileName,
    filePath: filePath,
    totalBytes: totalBytes,
    sentBytes: sentBytes ?? this.sentBytes,
    phase: phase ?? this.phase,
    uploadId: uploadId ?? this.uploadId,
    recordingPath: recordingPath,
    lectureId: lectureId ?? this.lectureId,
    outcome: outcome ?? this.outcome,
    retries: retries ?? this.retries,
    bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
    limit: limit ?? this.limit,
    isMembershipMissing: isMembershipMissing ?? this.isMembershipMissing,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'local_id': localId,
    'course_id': courseId,
    'title': title,
    'source_type': sourceType,
    'content_type': contentType,
    'file_name': fileName,
    'file_path': filePath,
    'total_bytes': totalBytes,
    'sent_bytes': sentBytes,
    'upload_id': uploadId,
    'recording_path': recordingPath,
  };
}

/// Seconds to wait before retry number [retries] (1, 2, 4 ... up to 30).
Duration retryDelay(int retries) {
  final seconds = 1 << retries.clamp(0, 5);
  return Duration(seconds: seconds > 30 ? 30 : seconds);
}
