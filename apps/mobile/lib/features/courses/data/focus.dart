import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/courses/domain/models.dart';

/// Only resume a course the current student can still access.
Course? focusedCourse(List<Course> courses, int? lastId) =>
    courses.where((course) => course.courseId == lastId).firstOrNull ??
    courses.firstOrNull;

final courseFocusProvider = NotifierProvider<CourseFocus, int?>(
  CourseFocus.new,
);

class CourseFocus extends Notifier<int?> {
  new([this._preferences]);

  final SharedPreferencesAsync? _preferences;
  late final SharedPreferencesAsync _storage =
      _preferences ?? SharedPreferencesAsync();
  Future<void> _writes = Future<void>.value();

  @override
  int? build() {
    final session = ref.watch(sessionProvider);
    final user = session.userId;
    void onAuthChange() {
      if (session.userId != user) ref.invalidateSelf();
    }

    session.addListener(onAuthChange);
    ref.onDispose(() => session.removeListener(onAuthChange));
    if (user != null && user.isNotEmpty) unawaited(_restore(ref, user));
    return null;
  }

  Future<void> _restore(Ref scope, String user) async {
    final int? saved;
    try {
      await _writes;
      saved = await _storage.getInt('study_coach.last_course.$user');
    } on Object {
      // Preferences can be unavailable or contain an older, incompatible type.
      return;
    }
    // A new account or a tap while reading disk wins over the saved value.
    if (scope.mounted && state == null && saved != null && saved > 0) {
      state = saved;
    }
  }

  void remember(int courseId) {
    final user = ref.read(sessionProvider).userId;
    if (user == null || user.isEmpty || courseId <= 0) return;
    state = courseId;
    // Keep rapid changes ordered without blocking navigation.
    _writes = _writes.then((_) async {
      try {
        await _storage.setInt('study_coach.last_course.$user', courseId);
      } on Object {
        // Keep the in-memory selection even if persistence fails.
      }
    });
  }
}
