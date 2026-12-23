import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';

void _warn(String message) =>
    developer.log(message, name: 'study_coach.courses', level: 900);

/// Keeps the student's chosen courses and their server memberships in step.
/// The API only shows a course's topics, lectures and plan to members.
class CourseMembership {
  const new(this._ref);

  final Ref _ref;

  /// Joins every selected course. Failures are logged, not thrown: the
  /// screens still work from simulated data in demo mode.
  Future<void> joinSelected() async {
    final api = _ref.read(studyCoachApiProvider);
    final ids = _ref.read(sessionProvider).selectedCourseIds;
    for (final courseId in ids) {
      try {
        await api.joinCourse(courseId);
      } on Object catch (error) {
        _warn('Could not join course $courseId: $error');
      }
    }
    _ref.invalidate(coursesProvider);
  }

  /// Adds a new subject on the server (which also joins it) and selects it.
  /// Returns null when it could not be created.
  Future<int?> createCourse(String name) async {
    try {
      final row = await _ref.read(studyCoachApiProvider).createCourse(name);
      final id = (row['course_id'] as num?)?.toInt();
      if (id == null) {
        return null;
      }
      final selected = _ref.read(sessionProvider).selectedCourseIds;
      _ref.read(sessionProvider.notifier).setSelectedCourses(<int>{
        ...selected,
        id,
      });
      _ref.invalidate(coursesProvider);
      return id;
    } on Object catch (error) {
      _warn('Could not create course: $error');
      return null;
    }
  }

  /// Joins the course an invite code opens and selects it. Returns the
  /// course id. Errors reach the caller, so the join screen can say why.
  Future<int> joinByInvite(String code) async {
    final row = await _ref.read(studyCoachApiProvider).joinByInvite(code);
    final id = (row['course_id'] as num?)?.toInt();
    if (id == null) {
      throw StateError('The join response had no course id');
    }
    final selected = _ref.read(sessionProvider).selectedCourseIds;
    _ref.read(sessionProvider.notifier).setSelectedCourses(<int>{
      ...selected,
      id,
    });
    _ref.invalidate(coursesProvider);
    return id;
  }

  /// After sign-in, uses the server's memberships as the selected courses.
  /// Keeps the local choice when the student has joined nothing yet.
  Future<void> loadFromServer() async {
    try {
      _ref.invalidate(coursesProvider);
      final courses = await _ref.read(coursesProvider.future);
      final joined = <int>{
        for (final Course course in courses)
          if (course.isMember) course.id,
      };
      if (joined.isNotEmpty) {
        _ref.read(sessionProvider.notifier).setSelectedCourses(joined);
      }
    } on Object catch (error) {
      _warn('Could not load course memberships: $error');
    }
  }
}

final courseMembershipProvider = Provider<CourseMembership>(
  CourseMembership.new,
);
