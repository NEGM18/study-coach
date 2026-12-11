import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/readiness/domain/readiness_entities.dart';
import 'package:study_coach/features/readiness/presentation/readiness_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class ReadinessScreen extends ConsumerStatefulWidget {
  const ReadinessScreen({required this.courseId, super.key});

  final int courseId;

  @override
  ConsumerState<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends ConsumerState<ReadinessScreen> {
  Set<int>? _selectedTopicIds;

  Set<int> _effectiveTopics(List<CourseTopicEntity> syllabusTopics) {
    final validIds = syllabusTopics.map((t) => t.topicId).toSet();
    if (_selectedTopicIds == null) {
      return validIds;
    }
    final filtered = _selectedTopicIds!.intersection(validIds);
    return filtered.isEmpty ? validIds : filtered;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topicsAsync = ref.watch(courseTopicsProvider(widget.courseId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.readinessTitle),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: SafeArea(
        child: topicsAsync.when(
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
                        ref.invalidate(courseTopicsProvider(widget.courseId)),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.coreRetryButton),
                  ),
                ],
              ),
            ),
          ),
          data: (topics) {
            final syllabusTopics = topics
                .where((t) => t.isSyllabusTopic)
                .toList(growable: false);

            if (syllabusTopics.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(24),
                  child: Text(
                    l10n.readinessNoTopicsEmpty,
                    style: theme.textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final activeSelection = _effectiveTopics(syllabusTopics);
            final query = ReadinessQuery(
              courseId: widget.courseId,
              topicIds: activeSelection,
            );
            final readinessAsync = ref.watch(examReadinessProvider(query));

            return ListView(
              padding: const EdgeInsetsDirectional.all(16),
              children: <Widget>[
                _ReadinessSummaryCard(
                  query: query,
                  readinessAsync: readinessAsync,
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.readinessSelectTopicsHeading,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.readinessSelectTopicsHint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: syllabusTopics
                      .map((topic) {
                        final isSelected = activeSelection.contains(
                          topic.topicId,
                        );
                        return FilterChip(
                          key: Key('readiness_topic_chip_${topic.topicId}'),
                          selected: isSelected,
                          label: Text(topic.name),
                          onSelected: (selected) {
                            setState(() {
                              final updated = Set<int>.of(activeSelection);
                              if (selected) {
                                updated.add(topic.topicId);
                              } else if (updated.length > 1) {
                                updated.remove(topic.topicId);
                              }
                              _selectedTopicIds = updated;
                            });
                          },
                        );
                      })
                      .toList(growable: false),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReadinessSummaryCard extends ConsumerWidget {
  const _ReadinessSummaryCard({
    required this.query,
    required this.readinessAsync,
  });

  final ReadinessQuery query;
  final AsyncValue<ExamReadinessEntity> readinessAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(20),
        child: readinessAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsetsDirectional.all(12),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(localizeApiError(error, l10n)),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(examReadinessProvider(query)),
                icon: const Icon(Icons.refresh),
                label: Text(l10n.coreRetryButton),
              ),
            ],
          ),
          data: (readiness) {
            final scorePercent = readiness.scorePercent;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.readinessScoreLabel,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (scorePercent != null) ...<Widget>[
                  Text(
                    l10n.masteryPercentLabel(scorePercent),
                    key: const Key('readiness_score_value'),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 10,
                      value: readiness.score!.clamp(0.0, 1.0),
                    ),
                  ),
                ] else
                  Text(
                    l10n.readinessUnassessedLabel,
                    key: const Key('readiness_unassessed_value'),
                    style: theme.textTheme.bodyLarge,
                  ),
                const SizedBox(height: 16),
                Text(
                  l10n.readinessCoverageLabel(
                    readiness.assessedTopicCount,
                    readiness.topicCount,
                    readiness.coveragePercent,
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
