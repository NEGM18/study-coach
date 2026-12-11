import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/presentation/lectures_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class LectureDetailScreen extends ConsumerStatefulWidget {
  const LectureDetailScreen({
    required this.courseId,
    required this.lectureId,
    super.key,
  });

  final int courseId;
  final int lectureId;

  @override
  ConsumerState<LectureDetailScreen> createState() =>
      _LectureDetailScreenState();
}

class _LectureDetailScreenState extends ConsumerState<LectureDetailScreen> {
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _syncPolling(AsyncValue<LectureEntity> lectureAsync) {
    final shouldPoll = lectureAsync.value?.status.isActiveJob ?? false;
    if (!shouldPoll) {
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }
    if (_pollTimer?.isActive ?? false) {
      return;
    }
    final interval = ref.read(lecturePollIntervalProvider);
    _pollTimer = Timer.periodic(interval, (_) {
      if (mounted) {
        ref.invalidate(lectureDetailProvider(widget.lectureId));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lectureAsync = ref.watch(lectureDetailProvider(widget.lectureId));
    _syncPolling(lectureAsync);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          lectureAsync.value?.title ?? l10n.coursesLecturesSectionTitle,
        ),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: SafeArea(
        child: lectureAsync.when(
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
                        ref.invalidate(lectureDetailProvider(widget.lectureId)),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.coreRetryButton),
                  ),
                ],
              ),
            ),
          ),
          data: (lecture) {
            if (lecture.status != LectureStatus.done) {
              return _JobStatusView(
                lecture: lecture,
                onRefresh: () =>
                    ref.invalidate(lectureDetailProvider(widget.lectureId)),
              );
            }
            return _TopicTaggedChunksView(
              courseId: widget.courseId,
              lecture: lecture,
            );
          },
        ),
      ),
    );
  }
}

class _JobStatusView extends StatelessWidget {
  const _JobStatusView({required this.lecture, required this.onRefresh});

  final LectureEntity lecture;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isFailed = lecture.status == LectureStatus.failed;
    final statusTitle = switch (lecture.status) {
      LectureStatus.pending => l10n.lecturesStatusPending,
      LectureStatus.processing => l10n.lecturesStatusProcessing,
      LectureStatus.failed => l10n.lecturesStatusFailed,
      LectureStatus.done => l10n.lecturesStatusDone,
    };
    final statusBody = switch (lecture.status) {
      LectureStatus.pending => l10n.lecturesProcessingPendingBody,
      LectureStatus.processing => l10n.lecturesProcessingRunningBody,
      LectureStatus.failed => l10n.lecturesProcessingFailedBody,
      LectureStatus.done => '',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (isFailed)
                  Icon(
                    Icons.error_outline,
                    size: 48,
                    color: theme.colorScheme.error,
                  )
                else
                  const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  l10n.lecturesProcessingCardTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Chip(label: Text(statusTitle)),
                const SizedBox(height: 12),
                Text(
                  statusBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  key: const Key('lecture_refresh_status_button'),
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.lecturesRefreshStatusButton),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicTaggedChunksView extends ConsumerWidget {
  const _TopicTaggedChunksView({required this.courseId, required this.lecture});

  final int courseId;
  final LectureEntity lecture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final chunksAsync = ref.watch(lectureChunksProvider(lecture.lectureId));
    final topicsAsync = ref.watch(courseTopicsProvider(courseId));

    final topicsById = <int, CourseTopicEntity>{
      for (final topic in topicsAsync.value ?? const <CourseTopicEntity>[])
        topic.topicId: topic,
    };

    return chunksAsync.when(
      loading: () => Center(child: Text(l10n.coreLoadingLabel)),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(localizeApiError(error, l10n), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () =>
                    ref.invalidate(lectureChunksProvider(lecture.lectureId)),
                icon: const Icon(Icons.refresh),
                label: Text(l10n.coreRetryButton),
              ),
            ],
          ),
        ),
      ),
      data: (chunks) {
        if (chunks.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(24),
              child: Text(l10n.lecturesChunksEmpty),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsetsDirectional.all(16),
          itemCount: chunks.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Text(
                l10n.lecturesChunksSectionTitle,
                style: Theme.of(context).textTheme.titleLarge,
              );
            }
            final chunk = chunks[index - 1];
            final topic = chunk.topicId != null
                ? topicsById[chunk.topicId!]
                : null;
            return _ChunkCard(chunk: chunk, topic: topic);
          },
        );
      },
    );
  }
}

class _ChunkCard extends StatefulWidget {
  const _ChunkCard({required this.chunk, required this.topic});

  final LectureChunkEntity chunk;
  final CourseTopicEntity? topic;

  @override
  State<_ChunkCard> createState() => _ChunkCardState();
}

class _ChunkCardState extends State<_ChunkCard> {
  static const int _collapseThreshold = 180;
  bool _isExpanded = false;

  void _showTopicDetails(BuildContext context, CourseTopicEntity topic) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(topic.name, style: theme.textTheme.titleLarge),
                if (topic.description.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(topic.description, style: theme.textTheme.bodyMedium),
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(l10n.lecturesTopicSheetClose),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final chunk = widget.chunk;
    final topic = widget.topic;
    final isLong = chunk.text.length > _collapseThreshold;
    final displayedText = isLong && !_isExpanded
        ? '${chunk.text.substring(0, _collapseThreshold)}…'
        : chunk.text;

    return Card(
      key: Key('chunk_card_${chunk.chunkId}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (topic != null)
                  ActionChip(
                    key: Key('chunk_topic_chip_${chunk.chunkId}'),
                    avatar: const Icon(Icons.sell_outlined, size: 16),
                    label: Text(topic.name),
                    onPressed: () => _showTopicDetails(context, topic),
                  )
                else
                  Chip(label: Text(l10n.lecturesChunkUntagged)),
                if (chunk.slideNo != null)
                  Chip(
                    label: Text(l10n.lecturesChunkSlideLabel(chunk.slideNo!)),
                  ),
                if (chunk.topicConfidence != null)
                  Chip(
                    label: Text(
                      l10n.lecturesChunkConfidenceLabel(
                        (chunk.topicConfidence! * 100).round(),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(displayedText, style: theme.textTheme.bodyLarge),
            if (isLong) ...<Widget>[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  key: Key('chunk_expand_button_${chunk.chunkId}'),
                  onPressed: () {
                    setState(() {
                      _isExpanded = !_isExpanded;
                    });
                  },
                  child: Text(
                    _isExpanded
                        ? l10n.lecturesChunkReadLess
                        : l10n.lecturesChunkReadMore,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
