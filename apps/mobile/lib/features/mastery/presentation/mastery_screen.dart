import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/mastery/domain/mastery_entities.dart';
import 'package:study_coach/features/mastery/presentation/mastery_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class MasteryScreen extends ConsumerWidget {
  const MasteryScreen({required this.courseId, super.key});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final masteryAsync = ref.watch(courseMasteryProvider(courseId));
    final topicsAsync = ref.watch(courseTopicsProvider(courseId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.masteryTitle),
        actions: <Widget>[
          const LanguageToggleButton(),
          IconButton(
            key: const Key('mastery_refresh_button'),
            tooltip: l10n.coreRetryButton,
            onPressed: () {
              ref
                ..invalidate(courseMasteryProvider(courseId))
                ..invalidate(courseTopicsProvider(courseId));
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: masteryAsync.when(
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
                        ref.invalidate(courseMasteryProvider(courseId)),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.coreRetryButton),
                  ),
                ],
              ),
            ),
          ),
          data: (masteryRows) {
            final syllabusTopics =
                (topicsAsync.value ?? const <CourseTopicEntity>[])
                    .where((topic) => topic.isSyllabusTopic)
                    .toList(growable: false);

            if (masteryRows.isEmpty && syllabusTopics.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.insights_outlined,
                        size: 48,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.masteryEmptyTitle,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.masteryEmptySubtitle,
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            final masteryByTopic = <int, TopicMasteryEntity>{
              for (final row in masteryRows) row.topicId: row,
            };

            final orderedTopicIds = syllabusTopics.isNotEmpty
                ? syllabusTopics.map((t) => t.topicId).toList(growable: false)
                : masteryRows.map((m) => m.topicId).toList(growable: false);

            final topicNames = <int, String>{
              for (final topic in syllabusTopics) topic.topicId: topic.name,
            };

            final assessedCount = orderedTopicIds
                .where(masteryByTopic.containsKey)
                .length;

            return ListView.separated(
              padding: const EdgeInsetsDirectional.all(16),
              itemCount: orderedTopicIds.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Card(
                    color: theme.colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(16),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.bar_chart_rounded,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              l10n.masterySummaryCard(
                                assessedCount,
                                orderedTopicIds.length,
                              ),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final topicId = orderedTopicIds[index - 1];
                final record = masteryByTopic[topicId];
                final topicTitle =
                    topicNames[topicId] ?? l10n.masteryTopicFallback(topicId);

                return Card(
                  key: Key('mastery_topic_card_$topicId'),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                topicTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              record != null
                                  ? l10n.masteryPercentLabel(
                                      record.masteryPercent,
                                    )
                                  : l10n.masteryNotStartedLabel,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: record != null
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: record?.mastery.clamp(0.0, 1.0) ?? 0.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
