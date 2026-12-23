import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/quiz_history.dart';
import 'package:study_coach/core/data/student_profile.dart';
import 'package:study_coach/core/data/student_school.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';

void _warn(String message) =>
    developer.log(message, name: 'study_coach.profile', level: 900);

/// Keeps the student's profile, exam dates and streak in step with the
/// server (`/me`, `/exam-dates`, `/study-sessions`).
///
/// With a real account the server is the source of truth: the screens show
/// its exam dates and its streak, counted from the plan tasks and quizzes
/// the student really did. Without one (local or demo sign-in) changes stay
/// on the phone, as before.
class ProfileSync {
  const new(this._ref);

  final Ref _ref;

  StudyCoachApi get _api => _ref.read(studyCoachApiProvider);

  SessionController get _session => _ref.read(sessionProvider.notifier);

  bool get _hasAccount => _ref.read(sessionProvider).hasServerAccount;

  /// After sign-in: loads the profile. Saves the sign-up name when the
  /// server has none yet. Failures are logged; the screens keep local data.
  Future<void> loadFromServer() async {
    if (!_hasAccount) {
      return;
    }
    try {
      final json = await _api.getProfile();
      if (!StudentProfile.isProfile(json)) {
        return;
      }
      final profile = StudentProfile.fromJson(json);
      _session.applyProfile(profile);
      _ref
          .read(studentSchoolProvider.notifier)
          .apply(university: profile.university, faculty: profile.faculty);
      final localName = _ref.read(sessionProvider).userName.trim();
      if (profile.displayName.isEmpty && localName.isNotEmpty) {
        await _api.updateProfile(<String, Object?>{'display_name': localName});
      }
    } on Object catch (error) {
      _warn('Could not load the profile: $error');
    }
  }

  /// Replaces the quiz history with the server's, so it survives a restart
  /// and another phone. Failures are logged; the screens keep local data.
  Future<void> loadQuizHistory() async {
    if (!_hasAccount) {
      return;
    }
    try {
      final history = QuizHistory.fromJson(await _api.getQuizResults());
      if (history != null) {
        _session.applyQuizHistory(history.records, history.totals);
      }
    } on Object catch (error) {
      _warn('Could not load the quiz history: $error');
    }
  }

  /// Saves the exam day of [courseId]. Returns false, and puts the old date
  /// back, when the server refused or couldn't be reached.
  Future<bool> setExamDate(int courseId, DateTime date) async {
    final day = DateTime(date.year, date.month, date.day);
    final before = _ref.read(sessionProvider).examDates[courseId];
    _session.setExamDate(courseId, day);
    if (!_hasAccount) {
      return true;
    }
    try {
      await _saveExamDate(courseId, examDayToJson(day));
      return true;
    } on Object catch (error) {
      _warn('Could not save the exam date of course $courseId: $error');
      _restoreExamDate(courseId, before);
      return false;
    }
  }

  /// Removes the exam day of [courseId]; false (and the date back) on failure.
  Future<bool> clearExamDate(int courseId) async {
    final before = _ref.read(sessionProvider).examDates[courseId];
    _session.clearExamDate(courseId);
    if (!_hasAccount) {
      return true;
    }
    try {
      await _api.clearExamDate(courseId);
      return true;
    } on Object catch (error) {
      _warn('Could not remove the exam date of course $courseId: $error');
      _restoreExamDate(courseId, before);
      return false;
    }
  }

  /// Saves the daily study time; false (and the old time back) on failure.
  Future<bool> setDailyMinutes(int minutes) async {
    final before = _ref.read(sessionProvider).dailyMinutes;
    _session.setDailyMinutes(minutes);
    return await _saveProfile(<String, Object?>{
      'daily_minutes': minutes,
    }, undo: () => _session.setDailyMinutes(before));
  }

  /// Saves the student's name; false (and the old name back) on failure.
  Future<bool> setDisplayName(String name) async {
    final trimmed = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) {
      return false;
    }
    final before = _ref.read(sessionProvider).userName;
    _session.setUserName(trimmed);
    return await _saveProfile(<String, Object?>{
      'display_name': trimmed,
    }, undo: () => _session.setUserName(before));
  }

  /// Saves the student's university and faculty; false (and the old values
  /// back) on failure.
  Future<bool> setSchool({
    required String university,
    required String faculty,
  }) async {
    String clean(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final school = _ref.read(studentSchoolProvider.notifier);
    final before = _ref.read(studentSchoolProvider);
    school.apply(university: clean(university), faculty: clean(faculty));
    return await _saveProfile(
      <String, Object?>{
        'university': clean(university),
        'faculty': clean(faculty),
      },
      undo: () =>
          school.apply(university: before.university, faculty: before.faculty),
    );
  }

  /// Checks or unchecks a plan task. A checked task counts today toward the
  /// streak with its minutes; unchecking it takes that back.
  Future<void> toggleTask(int courseId, PlanItem item) async {
    final key = planTaskKeyFor(courseId, item);
    _session.toggleTask(key);
    if (!_hasAccount) {
      return;
    }
    final isDone = _ref.read(sessionProvider).doneTaskKeys.contains(key);
    try {
      final json = isDone
          ? await _api.addStudySession(
              source: 'plan_task',
              sourceKey: key,
              courseId: courseId,
              minutes: item.minutes,
            )
          : await _api.removeStudySession(source: 'plan_task', sourceKey: key);
      _applyStats(json);
    } on Object catch (error) {
      _warn('Could not save the plan task $key: $error');
    }
  }

  /// Records a finished quiz: kept in the history, and today counts toward
  /// the streak with the time the quiz took.
  Future<void> finishQuiz(
    QuizRecord record, {
    required Duration elapsed,
    int? lectureId,
  }) async {
    _session.addQuiz(record);
    if (!_hasAccount) {
      return;
    }
    final scope = lectureId == null
        ? 'course-${record.courseId}'
        : 'lecture-$lectureId';
    final sourceKey = '$scope-${record.finishedAt.millisecondsSinceEpoch}';
    try {
      final json = await _api.addStudySession(
        source: 'quiz',
        sourceKey: sourceKey,
        courseId: record.courseId,
        minutes: quizMinutes(elapsed),
      );
      _applyStats(json);
    } on Object catch (error) {
      _warn('Could not save the finished quiz: $error');
    }
    if (record.total <= 0) {
      return;
    }
    try {
      final json = await _api.addQuizResult(
        courseId: record.courseId,
        lectureId: lectureId,
        title: record.title,
        questionCount: record.total,
        correctCount: record.correct,
        elapsedSeconds: elapsed.inSeconds.clamp(0, 86400),
        sourceKey: sourceKey,
      );
      final history = QuizHistory.fromJson(json);
      if (history != null) {
        _session.applyQuizTotals(history.totals);
      }
    } on Object catch (error) {
      _warn('Could not save the quiz to the history: $error');
    }
  }

  Future<void> _saveExamDate(int courseId, String examOn) async {
    try {
      await _api.setExamDate(courseId, examOn);
    } on ApiException catch (error) {
      // Setup can pick a date before the course join has reached the
      // server; join, then try once more.
      if (error.statusCode != 403) {
        rethrow;
      }
      await _api.joinCourse(courseId);
      await _api.setExamDate(courseId, examOn);
    }
  }

  void _restoreExamDate(int courseId, DateTime? before) {
    if (before == null) {
      _session.clearExamDate(courseId);
    } else {
      _session.setExamDate(courseId, before);
    }
  }

  Future<bool> _saveProfile(
    Json changes, {
    required void Function() undo,
  }) async {
    if (!_hasAccount) {
      return true;
    }
    try {
      await _api.updateProfile(changes);
      return true;
    } on Object catch (error) {
      _warn('Could not save the profile: $error');
      undo();
      return false;
    }
  }

  void _applyStats(Json json) {
    if (StudyStats.isStats(json)) {
      _session.applyStudyStats(StudyStats.fromJson(json));
    }
  }
}

/// The same key the plan screen uses to remember a checked task.
String planTaskKeyFor(int courseId, PlanItem item) =>
    '$courseId-${item.topicId}-${item.action.name}';

/// A quiz's time in whole minutes, at least 1 and at most 600.
int quizMinutes(Duration elapsed) {
  final minutes = (elapsed.inSeconds / 60).ceil();
  return minutes.clamp(1, 600);
}

final profileSyncProvider = Provider<ProfileSync>(ProfileSync.new);
