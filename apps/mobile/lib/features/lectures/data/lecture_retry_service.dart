import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

/// What happened when the student pressed "Try again" on a failed lecture.
enum LectureRetryOutcome {
  /// The server started the lecture again (or a classmate's retry already
  /// did), so the processing tracker comes back.
  started,

  /// This file was tried too many times; the student should upload a clearer
  /// file instead.
  limitReached,

  /// The request itself failed (no connection, server error).
  failed,
}

/// Starts a failed lecture again through `POST /lectures/{id}/retry`.
class LectureRetryService {
  const new(this._api);

  final StudyCoachApi _api;

  Future<LectureRetryOutcome> retry(int lectureId) async {
    try {
      await _api.retryLecture(lectureId);
      return LectureRetryOutcome.started;
    } on ApiException catch (error) {
      return switch (error.statusCode) {
        429 => LectureRetryOutcome.limitReached,
        // 409: the lecture is no longer failed, so it is already running.
        409 => LectureRetryOutcome.started,
        _ => LectureRetryOutcome.failed,
      };
    }
  }
}

final lectureRetryServiceProvider = Provider<LectureRetryService>(
  (ref) => LectureRetryService(ref.watch(studyCoachApiProvider)),
);
