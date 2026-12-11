import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/presentation/lectures_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class CourseDetailScreen extends ConsumerWidget {
  const CourseDetailScreen({required this.courseId, super.key});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeControllerProvider);
    final coursesAsync = ref.watch(coursesListProvider);
    final topicsAsync = ref.watch(courseTopicsProvider(courseId));
    final lecturesAsync = ref.watch(courseLecturesProvider(courseId));
    final joinState = ref.watch(joinCourseControllerProvider);

    CourseEntity? matchedCourse;
    final loadedCourses = coursesAsync.value;
    if (loadedCourses != null) {
      for (final item in loadedCourses) {
        if (item.courseId == courseId) {
          matchedCourse = item;
          break;
        }
      }
    }

    final isForbidden =
        (topicsAsync.error is ApiException &&
            (topicsAsync.error! as ApiException).kind ==
                ApiErrorKind.forbidden) ||
        (lecturesAsync.error is ApiException &&
            (lecturesAsync.error! as ApiException).kind ==
                ApiErrorKind.forbidden);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          matchedCourse?.displayName(locale.languageCode) ?? l10n.coursesTitle,
        ),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      floatingActionButton: isForbidden
          ? null
          : FloatingActionButton.extended(
              key: const Key('course_upload_lecture_fab'),
              onPressed: () => context.push('/courses/$courseId/upload'),
              icon: const Icon(Icons.upload_file),
              label: Text(l10n.coursesUploadLectureButton),
            ),
      body: SafeArea(
        child: isForbidden
            ? _JoinCoursePrompt(
                courseId: courseId,
                isJoining: joinState.isLoading,
              )
            : ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 96),
                children: <Widget>[
                  Text(
                    l10n.coursesProgressSectionTitle,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      FilledButton.tonalIcon(
                        key: const Key('course_nav_mastery_button'),
                        onPressed: () =>
                            context.push('/courses/$courseId/mastery'),
                        icon: const Icon(Icons.bar_chart_rounded),
                        label: Text(l10n.coursesNavMastery),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('course_nav_readiness_button'),
                        onPressed: () =>
                            context.push('/courses/$courseId/readiness'),
                        icon: const Icon(Icons.verified_outlined),
                        label: Text(l10n.coursesNavReadiness),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('course_nav_study_plan_button'),
                        onPressed: () =>
                            context.push('/courses/$courseId/study-plan'),
                        icon: const Icon(Icons.event_note_outlined),
                        label: Text(l10n.coursesNavStudyPlan),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.coursesTopicsSectionTitle,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  _TopicsSection(courseId: courseId, topicsAsync: topicsAsync),
                  const SizedBox(height: 28),
                  Text(
                    l10n.coursesLecturesSectionTitle,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  _LecturesSection(
                    courseId: courseId,
                    lecturesAsync: lecturesAsync,
                  ),
                ],
              ),
      ),
    );
  }
}

class _JoinCoursePrompt extends ConsumerWidget {
  const _JoinCoursePrompt({required this.courseId, required this.isJoining});

  final int courseId;
  final bool isJoining;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.group_add_outlined,
                  size: 48,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.coursesJoinTitle,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.coursesJoinSubtitle,
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const Key('join_course_button'),
                  onPressed: isJoining
                      ? null
                      : () async {
                          final joined = await ref
                              .read(joinCourseControllerProvider.notifier)
                              .join(courseId);
                          if (joined) {
                            ref.invalidate(courseLecturesProvider(courseId));
                          }
                        },
                  child: isJoining
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.coursesJoinButton),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicsSection extends ConsumerWidget {
  const _TopicsSection({required this.courseId, required this.topicsAsync});

  final int courseId;
  final AsyncValue<List<CourseTopicEntity>> topicsAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return topicsAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsetsDirectional.all(16),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => Card(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(localizeApiError(error, l10n)),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => ref.invalidate(courseTopicsProvider(courseId)),
                icon: const Icon(Icons.refresh),
                label: Text(l10n.coreRetryButton),
              ),
            ],
          ),
        ),
      ),
      data: (topics) {
        final visibleTopics = topics
            .where((t) => t.isSyllabusTopic)
            .toList(growable: false);
        if (visibleTopics.isEmpty) {
          return Text(l10n.coursesTopicsEmpty);
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: visibleTopics
              .map((topic) => Chip(label: Text(topic.name)))
              .toList(growable: false),
        );
      },
    );
  }
}

class _LecturesSection extends ConsumerWidget {
  const _LecturesSection({required this.courseId, required this.lecturesAsync});

  final int courseId;
  final AsyncValue<List<LectureEntity>> lecturesAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return lecturesAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsetsDirectional.all(16),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => Card(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(localizeApiError(error, l10n)),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    ref.invalidate(courseLecturesProvider(courseId)),
                icon: const Icon(Icons.refresh),
                label: Text(l10n.coreRetryButton),
              ),
            ],
          ),
        ),
      ),
      data: (lectures) {
        if (lectures.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(20),
              child: Text(l10n.coursesLecturesEmpty),
            ),
          );
        }
        return Column(
          children: lectures
              .map(
                (lecture) => Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: _LectureTile(courseId: courseId, lecture: lecture),
                ),
              )
              .toList(growable: false),
        );
      },
    );
  }
}

class _LectureTile extends StatelessWidget {
  const _LectureTile({required this.courseId, required this.lecture});

  final int courseId;
  final LectureEntity lecture;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusLabel = switch (lecture.status) {
      LectureStatus.pending => l10n.lecturesStatusPending,
      LectureStatus.processing => l10n.lecturesStatusProcessing,
      LectureStatus.done => l10n.lecturesStatusDone,
      LectureStatus.failed => l10n.lecturesStatusFailed,
    };
    final sourceIcon = switch (lecture.sourceType) {
      LectureSourceType.pdf => Icons.picture_as_pdf_outlined,
      LectureSourceType.slides => Icons.slideshow_outlined,
      LectureSourceType.audio => Icons.graphic_eq_outlined,
    };

    return Card(
      key: Key('lecture_tile_${lecture.lectureId}'),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 6,
        ),
        leading: Icon(sourceIcon),
        title: Text(
          lecture.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(statusLabel),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            context.push('/courses/$courseId/lectures/${lecture.lectureId}'),
      ),
    );
  }
}
