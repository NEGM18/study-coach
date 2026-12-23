import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';

/// Today's tasks for one course, as the plan screen shows them.
class CoursePlan {
  const new(this.course, this.items, this.topicNames);

  final Course course;
  final List<PlanItem> items;
  final Map<int, String> topicNames;
}

/// Plan tasks for every selected course, top items first, capped at the
/// student's daily minutes. Shared by the plan screen and study reminders.
final FutureProviderFamily<List<CoursePlan>, bool> todayPlanProvider =
    FutureProvider.family<List<CoursePlan>, bool>((ref, isArabic) async {
      final session = ref.watch(sessionProvider);
      final courses = await ref.watch(coursesProvider.future);
      final mine =
          courses
              .where((course) => session.selectedCourseIds.contains(course.id))
              .toList()
            ..sort(
              (a, b) => (session.daysUntilExam(a.id) ?? 999).compareTo(
                session.daysUntilExam(b.id) ?? 999,
              ),
            );
      final plans = <CoursePlan>[];
      var budget = session.dailyMinutes;
      for (final course in mine.take(2)) {
        final items = await ref.watch(studyPlanProvider(course.id).future);
        final topics = await ref.watch(topicsProvider(course.id).future);
        final picked = <PlanItem>[];
        for (final item in items) {
          if (budget - item.minutes < 0 || picked.length >= 3) {
            break;
          }
          budget -= item.minutes;
          picked.add(item);
        }
        if (picked.isNotEmpty) {
          plans.add(
            CoursePlan(course, picked, <int, String>{
              for (final topic in topics)
                topic.id: topic.displayName(isArabic: isArabic),
            }),
          );
        }
      }
      return plans;
    });
