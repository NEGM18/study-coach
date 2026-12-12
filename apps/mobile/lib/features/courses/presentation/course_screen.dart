import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/courses/data/courses.dart';
import 'package:study_coach/features/courses/data/focus.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/courses/presentation/library_screen.dart';
import 'package:study_coach/features/lectures/presentation/lecture_list.dart';
import 'package:study_coach/features/readiness/presentation/progress_screen.dart';
import 'package:study_coach/features/study_plan/presentation/plan_screen.dart';

class CourseScreen extends ConsumerWidget {
  const new(this.id, this.page, {super.key, this.afterQuiz = false});
  final int id;
  final int page;
  final bool afterQuiz;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final active = courses.where((c) => c.courseId == id).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: active == null
            ? Text(t.courses)
            : PopupMenuButton<Course>(
                tooltip: t.switchCourse,
                initialValue: active,
                onSelected: (course) {
                  if (course.courseId == id) return;
                  ref
                      .read(courseFocusProvider.notifier)
                      .remember(course.courseId);
                  context.go('/courses/${course.courseId}?tab=$page');
                },
                itemBuilder: (context) => [
                  for (final course in courses)
                    PopupMenuItem(
                      value: course,
                      child: Text(courseName(context, course)),
                    ),
                ],
                child: SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          active.code,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 19),
                    ],
                  ),
                ),
              ),
        actions: const [LanguageButton(), SizedBox(width: 8)],
      ),
      bottomNavigationBar: StudyNavigation(id: id, page: page),
      body: PageWidth(
        DataView(
          ref.watch(topicsProvider(id)),
          (topics) => switch (page) {
            1 => ProgressScreen(id, topics, key: ValueKey(id)),
            2 => PlanScreen(
              id,
              topics,
              afterQuiz: afterQuiz,
              key: ValueKey((id, afterQuiz)),
            ),
            _ => CourseContents(id, topics, key: ValueKey(id)),
          },
          () => ref.invalidate(topicsProvider(id)),
        ),
      ),
    );
  }
}

class CourseContents extends ConsumerStatefulWidget {
  const new(this.id, this.topics, {super.key});
  final int id;
  final List<Topic> topics;
  @override
  ConsumerState<CourseContents> createState() => _CourseContentsState();
}

class _CourseContentsState extends ConsumerState<CourseContents> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final id = widget.id;
    return ListView(
      padding: gutters,
      children: [
        DataView(ref.watch(coursesProvider), (list) {
          final course = list.where((c) => c.courseId == id).firstOrNull;
          return course == null ? Notice(t.missing) : CourseCover(course);
        }, () => ref.invalidate(coursesProvider)),
        const SizedBox(height: 20),
        StudyTabs([t.lectures, t.topics], tab, (i) => setState(() => tab = i)),
        if (tab == 0)
          LectureList(id)
        else if (widget.topics.isEmpty)
          Notice(t.noTopics)
        else
          for (final topic in widget.topics) ...[
            ExpansionTile(
              tilePadding: EdgeInsetsDirectional.zero,
              leading: const BadgeIcon(Icons.bookmark_border_rounded),
              title: Text(topic.name, style: context.fonts.titleMedium),
              enabled: topic.description.isNotEmpty,
              showTrailingIcon: topic.description.isNotEmpty,
              expandedAlignment: AlignmentDirectional.centerStart,
              childrenPadding: const EdgeInsetsDirectional.only(bottom: 12),
              children: [Text(topic.description)],
            ),
            const Divider(),
          ],
      ],
    );
  }
}
