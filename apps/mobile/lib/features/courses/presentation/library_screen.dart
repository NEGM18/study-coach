import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/theme/coach_art.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/courses/data/courses.dart';
import 'package:study_coach/features/courses/data/focus.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';
import 'package:study_coach/features/study_plan/data/plan.dart';
import 'package:study_coach/features/study_plan/presentation/plan_screen.dart';

String courseName(BuildContext context, Course course) =>
    context.arabic && course.nameAr.isNotEmpty ? course.nameAr : course.name;

class LibraryScreen extends ConsumerWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final courses = ref.watch(coursesProvider);
    final last = ref.watch(courseFocusProvider);
    final active = focusedCourse(courses.value ?? [], last);
    final fullName = session.name?.trim() ?? '';
    final name = fullName.split(RegExp(r'\s+')).first;
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        title: const Wordmark(),
        actions: [
          const LanguageButton(),
          PopupMenuButton<int>(
            tooltip: t.account,
            onSelected: (_) async {
              try {
                await session.signOut();
              } on Exception {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.t.failedLogout)),
                  );
                }
              }
            },
            itemBuilder: (context) => [
              if (fullName.isNotEmpty)
                PopupMenuItem(enabled: false, child: Text(fullName)),
              PopupMenuItem(value: 1, child: Text(t.signout)),
            ],
            icon: CircleAvatar(
              radius: 18,
              backgroundColor: context.colors.surfaceContainerHighest,
              foregroundColor: context.colors.primary,
              child: name.isEmpty
                  ? const Icon(Icons.person_outline_rounded, size: 21)
                  : Text(
                      name.characters.first.toUpperCase(),
                      style: context.fonts.titleMedium?.copyWith(
                        color: context.colors.primary,
                      ),
                      textScaler: TextScaler.noScaling,
                    ),
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      bottomNavigationBar: active == null
          ? null
          : StudyNavigation(id: active.courseId, page: 0, library: true),
      body: PageWidth(
        RefreshIndicator(
          onRefresh: () async {
            if (active != null) {
              final id = active.courseId;
              ref
                ..invalidate(topicsProvider(id))
                ..invalidate(lecturesProvider(id))
                ..invalidate(planProvider(id));
            }
            ref.invalidate(coursesProvider);
            await ref
                .read(coursesProvider.future)
                .then<void>((_) {}, onError: (Object _) {});
          },
          child: ListView(
            padding: gutters,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              DataView(courses, (list) {
                if (list.isEmpty || active == null) return Notice(t.noCourses);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      name.isEmpty ? t.backToStudy : t.helloName(name),
                      style: context.fonts.headlineLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 16),
                    _NextStep(course: active),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            t.courses,
                            style: context.fonts.titleLarge,
                          ),
                        ),
                        const SizedBox(width: 9),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 9,
                              vertical: 2,
                            ),
                            child: Text(
                              '${list.length}',
                              style: context.fonts.labelMedium?.copyWith(
                                color: context.colors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final course in list)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 10),
                        child: CourseCover(
                          course,
                          onTap: () {
                            ref
                                .read(courseFocusProvider.notifier)
                                .remember(course.courseId);
                            context.go('/courses/${course.courseId}');
                          },
                        ),
                      ),
                  ],
                );
              }, () => ref.invalidate(coursesProvider)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A focused course needs at most its plan and one extra request. Other courses
/// stay fully accessible even if those requests are slow or fail.
class _NextStep extends ConsumerWidget {
  const new({required this.course});
  final Course course;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = course.courseId;
    final t = context.t;
    final name = courseName(context, course);
    void visit(String path) {
      ref.read(courseFocusProvider.notifier).remember(id);
      context.go('/courses/$id$path');
    }

    final plan = ref.watch(planProvider(id));
    final first = plan.value?.firstOrNull;
    if (first != null) {
      final topic = ref
          .watch(topicsProvider(id))
          .value
          ?.where((v) => v.topicId == first.topicId)
          .firstOrNull;
      if (topic != null) {
        final task = switch (first.action) {
          'review' => t.review,
          'practice' => t.practice,
          _ => t.assess,
        };
        return _FocusCard(
          label: t.forToday,
          title: topic.name,
          detail: '$task  ·  ${first.minutes} ${t.minutes}',
          action: t.startFocus,
          onTap: () {
            ref.read(courseFocusProvider.notifier).remember(id);
            unawaited(startFocus(context, first, topic.name));
          },
        );
      }
    } else if (plan.hasValue) {
      final lectures = ref.watch(lecturesProvider(id));
      final lecture = lectures.value
          ?.where((l) => l.status == 'done')
          .firstOrNull;
      if (lecture != null) {
        return _FocusCard(
          label: t.newest,
          title: lecture.title,
          detail: course.code,
          action: t.openLesson,
          onTap: () => visit('/lectures/${lecture.lectureId}'),
        );
      }
      if (lectures.value?.isEmpty ?? false) {
        return _FocusCard(
          label: t.startHere,
          title: name,
          detail: course.code,
          action: t.addFirst,
          onTap: () => visit('/upload'),
        );
      }
    }
    return _FocusCard(
      label: t.nextUp,
      title: name,
      detail: course.code,
      action: t.openCourse,
      onTap: () => visit(''),
    );
  }
}

class _FocusCard extends StatelessWidget {
  const new({
    required this.label,
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
  });
  final String label;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final simple =
          MediaQuery.textScalerOf(context).scale(16) > 21 || box.maxWidth < 300;
      final size = simple ? 0.0 : (box.maxWidth * .445).clamp(133.0, 195.0);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22353de0),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  Color(0xff3139bf),
                  Color(0xff4647dc),
                  Color(0xff6c61ee),
                ],
              ),
            ),
            child: Stack(
              alignment: AlignmentDirectional.centerEnd,
              children: [
                const Positioned.fill(child: Orbit(bright: true)),
                if (!simple)
                  PositionedDirectional(end: 4, child: CoachArt(size: size)),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(20, 20, size + 8, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.bolt_rounded,
                            color: Ink.sun,
                            size: 20,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              label,
                              style: context.fonts.titleSmall?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        style: context.fonts.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontSize: 24,
                          height: 1.24,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        detail,
                        style: context.fonts.bodySmall?.copyWith(
                          fontSize: 14,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 19),
                      FilledButton(
                        key: const Key('next-action'),
                        onPressed: onTap,
                        style: FilledButton.styleFrom(
                          backgroundColor: Ink.sun,
                          foregroundColor: Ink.navy,
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                action,
                                style: context.fonts.titleSmall?.copyWith(
                                  color: Ink.navy,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class StudyNavigation extends StatelessWidget {
  const new({
    required this.id,
    required this.page,
    this.library = false,
    super.key,
  });
  final int id;
  final int page;
  final bool library;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        color: context.colors.surface,
      ),
      child: NavigationBar(
        selectedIndex: page,
        onDestinationSelected: (n) {
          if (n != page) context.go('/courses/$id?tab=$n');
        },
        destinations: [
          NavigationDestination(
            icon: Icon(
              library ? Icons.home_outlined : Icons.auto_stories_outlined,
            ),
            selectedIcon: Icon(
              library ? Icons.home_rounded : Icons.auto_stories_rounded,
            ),
            label: library ? t.home : t.course,
          ),
          NavigationDestination(
            icon: const Icon(Icons.insights_rounded),
            label: t.progress,
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_note_outlined),
            selectedIcon: const Icon(Icons.event_note_rounded),
            label: t.plan,
          ),
        ],
      ),
    );
  }
}

class CourseCover extends StatelessWidget {
  const new(this.course, {super.key, this.onTap});
  final Course course;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final detail = onTap == null;
    final i = course.courseId - 1;
    final colors = context.colors;
    final tint = Ink.covers[i % Ink.covers.length];
    final compact =
        MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 355;
    final variant = i % 4;
    final image = Hero(
      tag: 'cover-${course.courseId}',
      child: SubjectArt(variant, size: detail ? 108 : 51),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail) ...[
          Text(
            course.code,
            style: context.fonts.labelMedium?.copyWith(color: Ink.navy),
          ),
          const SizedBox(height: 5),
        ],
        Text(
          courseName(context, course),
          style: detail
              ? context.fonts.titleLarge?.copyWith(color: Ink.navy)
              : context.fonts.titleMedium?.copyWith(fontSize: 16),
        ),
        if (!detail) ...[
          const SizedBox(height: 3),
          Text(course.code, style: context.fonts.bodySmall),
        ],
      ],
    );
    return Material(
      color: detail ? tint : colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(detail ? 24 : 20),
        side: detail
            ? BorderSide.none
            : BorderSide(color: colors.outlineVariant.withValues(alpha: .74)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsetsDirectional.all(detail ? 20 : 12),
          child: Row(
            children: [
              if (!detail && !compact) ...[
                Container(
                  width: 58,
                  height: 58,
                  alignment: AlignmentDirectional.center,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: image,
                ),
                const SizedBox(width: 14),
              ],
              Expanded(child: text),
              if (detail && !compact) ...[const SizedBox(width: 8), image],
              if (!detail) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                  size: 23,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
