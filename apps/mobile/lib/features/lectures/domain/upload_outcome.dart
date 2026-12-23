/// What happened to an upload, from `POST /lectures`.
///
/// Shared processing for a class: when a classmate in the same course
/// already uploaded the exact same file, the API returns their lecture
/// instead of processing the file again (`is_shared`). Only its content is
/// shared; quizzes, mastery and the study plan stay the student's own.
enum UploadOutcome {
  /// A new lecture: it is being processed now.
  newLecture,

  /// A classmate's lecture that is already processed: ready at once.
  sharedReady,

  /// A classmate's lecture still being processed: ready for both together.
  sharedProcessing,

  /// The student had already uploaded this file.
  ownAgain;

  /// Reads the upload response. Older APIs send no `is_shared`: a new lecture.
  static UploadOutcome fromResponse(Map<String, Object?> json) {
    if (json['is_shared'] != true) {
      return UploadOutcome.newLecture;
    }
    if (json['is_own_upload'] == true) {
      return UploadOutcome.ownAgain;
    }
    return json['status'] == 'done'
        ? UploadOutcome.sharedReady
        : UploadOutcome.sharedProcessing;
  }

  /// True when the lecture came from a classmate's upload.
  bool get isFromClassmate =>
      this == UploadOutcome.sharedReady ||
      this == UploadOutcome.sharedProcessing;
}
