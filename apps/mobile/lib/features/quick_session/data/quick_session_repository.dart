import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/quick_session/domain/quick_session_plan.dart';

/// Where a quick session starts: the plan and the lecture its questions come
/// from.
class QuickSessionTarget {
  const new({required this.plan, required this.lectureId});

  final QuickSessionPlan plan;
  final int lectureId;

  /// The short quiz this session opens.
  String get location =>
      '/quiz/$lectureId?course=${plan.courseId}&max=${plan.questionCount}';
}

/// Builds a quick session of the given minutes from the student's weakest
/// course.
final FutureProviderFamily<QuickSessionTarget, int> quickSessionTargetProvider =
    FutureProvider.family<QuickSessionTarget, int>((ref, minutes) async {
      final courses = await ref.watch(coursesProvider.future);
      final selected = ref.read(sessionProvider).selectedCourseIds;
      final candidates = _candidateCourseIds(courses, selected);
      final averages = <int, double>{};
      for (final id in candidates) {
        final average = await _averageFor(ref, id);
        if (average != null) {
          averages[id] = average;
        }
      }
      final plan =
          planQuickSession(
            courseIds: candidates,
            averageByCourse: averages,
            minutes: minutes,
          ) ??
          QuickSessionPlan(
            courseId: 1,
            questionCount: questionsForMinutes(minutes),
          );
      final lecture = await ref.watch(
        latestLectureProvider(plan.courseId).future,
      );
      return QuickSessionTarget(
        plan: plan,
        lectureId: lecture?.id ?? demoLectureId,
      );
    });

/// The student's courses: joined ones first, else the ones picked at set-up,
/// else every course.
List<int> _candidateCourseIds(List<Course> courses, Set<int> selected) {
  final joined = courses.where((c) => c.isMember).map((c) => c.id).toList();
  if (joined.isNotEmpty) {
    return joined;
  }
  final picked = courses
      .where((c) => selected.contains(c.id))
      .map((c) => c.id)
      .toList();
  return picked.isNotEmpty ? picked : courses.map((c) => c.id).toList();
}

Future<double?> _averageFor(Ref ref, int courseId) async {
  try {
    return averageMastery(await ref.watch(masteryProvider(courseId).future));
  } on Exception {
    return null;
  }
}
