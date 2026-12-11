import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';
import 'package:study_coach/features/study_plan/presentation/study_plan_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class StudyPlanScreen extends ConsumerWidget {
  const StudyPlanScreen({required this.courseId, super.key});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final planAsync = ref.watch(courseStudyPlanProvider(courseId));
    final topicsAsync = ref.watch(courseTopicsProvider(courseId));
    final theme = Theme.of(context);

    final topicNames = <int, String>{
      for (final topic in topicsAsync.value ?? const <CourseTopicEntity>[])
        topic.topicId: topic.name,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.studyPlanTitle),
        actions: <Widget>[
          const LanguageToggleButton(),
          IconButton(
            key: const Key('study_plan_refresh_button'),
            tooltip: l10n.coreRetryButton,
            onPressed: () => ref.invalidate(courseStudyPlanProvider(courseId)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: planAsync.when(
          loading: () => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(l10n.coreLoadingLabel),
              ],
            ),
          ),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    localizeApiError(error, l10n),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () =>
                        ref.invalidate(courseStudyPlanProvider(courseId)),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.coreRetryButton),
                  ),
                ],
              ),
            ),
          ),
          data: (activities) {
            if (activities.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.event_note_outlined,
                        size: 48,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.studyPlanEmptyTitle,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.studyPlanEmptySubtitle,
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            final totalMinutes = activities.fold<int>(
              0,
              (sum, item) => sum + item.minutes,
            );

            return ListView.separated(
              padding: const EdgeInsetsDirectional.all(16),
              itemCount: activities.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Card(
                    color: theme.colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(16),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.schedule_outlined,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              l10n.studyPlanTotalMinutesCard(totalMinutes),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final activity = activities[index - 1];
                final title =
                    topicNames[activity.topicId] ??
                    l10n.masteryTopicFallback(activity.topicId);
                return _StudyPlanActivityCard(
                  activity: activity,
                  topicTitle: title,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _StudyPlanActivityCard extends StatelessWidget {
  const _StudyPlanActivityCard({
    required this.activity,
    required this.topicTitle,
  });

  final StudyPlanActivityEntity activity;
  final String topicTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final actionLabel = switch (activity.action) {
      StudyActionType.assess => l10n.studyPlanActionAssess,
      StudyActionType.practice => l10n.studyPlanActionPractice,
      StudyActionType.review => l10n.studyPlanActionReview,
    };
    final masteryPercent = activity.masteryPercent;

    return Card(
      key: Key('study_plan_item_${activity.position}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(l10n.studyPlanPriorityBadge(activity.position)),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(actionLabel),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.timer_outlined, size: 16),
                  label: Text(l10n.studyPlanMinutesBadge(activity.minutes)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(topicTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              masteryPercent != null
                  ? l10n.masteryPercentLabel(masteryPercent)
                  : l10n.masteryNotStartedLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
