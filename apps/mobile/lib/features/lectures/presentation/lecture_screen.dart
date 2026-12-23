import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/audio/lecture_player.dart';
import 'package:study_coach/core/data/lecture_topics.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/lectures/data/lecture_retry_service.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Lecture: Summary and Content tabs, plus quick starts for cards and quiz.
class LectureScreen extends ConsumerStatefulWidget {
  const new({required this.lectureId, this.startAt, super.key});

  final int lectureId;

  /// Seconds into the recording to play from when the screen opens, e.g.
  /// from a quiz answer's "read this part, 27:15". Null opens it normally.
  final double? startAt;

  @override
  ConsumerState<LectureScreen> createState() => _LectureScreenState();
}

class _LectureScreenState extends ConsumerState<LectureScreen> {
  static const Duration _pollEvery = Duration(seconds: 3);
  Timer? _poll;

  int get lectureId => widget.lectureId;

  @override
  void initState() {
    super.initState();
    final startAt = widget.startAt;
    if (startAt != null && startAt >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          return;
        }
        final isPlaying = await ref
            .read(lecturePlayerProvider(lectureId))
            .playFrom(startAt);
        if (!isPlaying && mounted) {
          showAppSnack(
            context,
            AppLocalizations.of(context).recordingUnavailable,
          );
        }
      });
    }
    // Re-reads the status while the server works, so the tracker moves and
    // the screen switches to the summary as soon as processing is done.
    _poll = Timer.periodic(_pollEvery, (_) {
      final current = ref.read(lectureProvider(lectureId)).value;
      final stage = current?.effectiveStage;
      if (stage == LectureStage.done || stage == LectureStage.failed) {
        return;
      }
      ref.invalidate(lectureProvider(lectureId));
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (widget.startAt != null) {
      // Keeps the player alive for the start-at playback.
      ref.watch(lecturePlayerProvider(lectureId));
    }
    ref.listen<AsyncValue<Lecture>>(lectureProvider(lectureId), (
      previous,
      next,
    ) {
      final before = previous?.value?.status;
      final now = next.value;
      if (now != null &&
          before != null &&
          before != LectureStatus.done &&
          now.status == LectureStatus.done) {
        ref
          ..invalidate(summaryProvider(lectureId))
          ..invalidate(transcriptProvider(lectureId))
          ..invalidate(questionsProvider(lectureId))
          ..invalidate(lecturesProvider(now.courseId));
      }
    });
    final lecture = ref.watch(lectureProvider(lectureId));
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: lecture.when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          onRetry: () => ref.invalidate(lectureProvider(lectureId)),
        ),
        data: (value) {
          final course = ref.watch(courseProvider(value.courseId)).value;
          final isArabic = isArabicContext(context);
          return DefaultTabController(
            length: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ScreenHeader(title: value.displayTitle(isArabic: isArabic)),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 20,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      if (course != null)
                        StatusPill(
                          label: course.displayName(isArabic: isArabic),
                          color: AppColors.accent,
                        ),
                      StatusPill(
                        label: sourceLabel(l10n, value.sourceType),
                        color: AppColors.textSecondary,
                        icon: sourceIcon(value.sourceType),
                      ),
                      LectureStatusPill(status: value.status),
                      if (value.isSharedByClassmate)
                        StatusPill(
                          label: l10n.sharedWithClass,
                          color: AppColors.info,
                          icon: Icons.groups_rounded,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (value.status != LectureStatus.done)
                  Expanded(child: _ProcessingTracker(lecture: value))
                else ...<Widget>[
                  _PillTabs(tabs: <String>[l10n.tabSummary, l10n.tabContent]),
                  Expanded(
                    child: TabBarView(
                      children: <Widget>[
                        _SummaryTab(lecture: value),
                        _ContentTab(lecture: value),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

String sourceLabel(AppLocalizations l10n, SourceType type) => switch (type) {
  SourceType.audio => l10n.typeAudio,
  SourceType.slides => l10n.typeSlides,
  SourceType.pdf => l10n.typePdf,
};

class _PillTabs extends StatelessWidget {
  const new({required this.tabs});

  final List<String> tabs;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsetsDirectional.symmetric(horizontal: 20),
      padding: const EdgeInsetsDirectional.all(4),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: TabBar(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: textTheme.labelLarge,
        labelColor: AppColors.textPrimary,
        unselectedLabelColor: AppColors.textSecondary,
        indicator: BoxDecoration(
          color: const Color(0x598B5CF6),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        tabs: <Widget>[for (final tab in tabs) Tab(text: tab, height: 38)],
      ),
    );
  }
}

class _SummaryTab extends ConsumerWidget {
  const new({required this.lecture});

  final Lecture lecture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final summary = ref.watch(summaryProvider(lecture.id));
    final textTheme = Theme.of(context).textTheme;
    return summary.when(
      loading: () => const LoadingView(),
      error: (_, _) =>
          ErrorView(onRetry: () => ref.invalidate(summaryProvider(lecture.id))),
      data: (points) => ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
        children: <Widget>[
          if (lecture.isFallback) ...<Widget>[
            InfoBanner(
              title: l10n.fallbackContentTitle,
              text: l10n.fallbackContentBody,
              color: AppColors.warning,
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.keyPoints(points.length),
                  style: textTheme.titleLarge,
                ),
              ),
              const Icon(
                Icons.format_quote_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                l10n.inProfessorsWords,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final point in points)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: GlassCard(
                child: SummaryQuote(lecture: lecture, point: point),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: AppButton(
                  label: l10n.quizCount(5),
                  icon: Icons.checklist_rounded,
                  onPressed: () => context.push('/quiz/${lecture.id}'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: switch (ref.watch(
                    flashcardCountProvider(lecture.id),
                  )) {
                    AsyncData(:final value) when value > 0 => l10n.cardsCount(
                      value,
                    ),
                    _ => l10n.flashcardsTitle,
                  },
                  kind: AppButtonKind.ghost,
                  icon: Icons.style_rounded,
                  onPressed: () => context.push('/flashcards/${lecture.id}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The lecture's excerpts in order, with Model C's topic on each and chips
/// to show one topic at a time ("All · 14", "Deadlocks · 9").
class _ContentTab extends ConsumerStatefulWidget {
  const new({required this.lecture});

  final Lecture lecture;

  @override
  ConsumerState<_ContentTab> createState() => _ContentTabState();
}

class _ContentTabState extends ConsumerState<_ContentTab> {
  /// The chosen chip; null is "All".
  int? _topicId;

  Lecture get lecture => widget.lecture;

  /// Only recorded lectures have audio to play; slides and PDFs show text.
  bool get hasRecording => lecture.sourceType == SourceType.audio;

  @override
  Widget build(BuildContext context) {
    final transcript = ref.watch(transcriptProvider(lecture.id));
    final topics =
        ref.watch(topicsProvider(lecture.courseId)).value ?? const <Topic>[];
    final names = topicNames(topics, isArabic: isArabicContext(context));
    return transcript.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorView(
        onRetry: () => ref.invalidate(transcriptProvider(lecture.id)),
      ),
      data: (segments) {
        final counts = lectureTopicCounts(segments, names);
        // A topic that no longer has excerpts (after a reload) shows all.
        final topicId = counts.any((count) => count.topicId == _topicId)
            ? _topicId
            : null;
        final shown = segmentsForTopic(segments, topicId);
        return ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
          children: <Widget>[
            if (hasRecording) ...<Widget>[
              _PlayerBar(
                lectureId: lecture.id,
                total: segments.isEmpty ? 0 : segments.last.end,
              ),
              const SizedBox(height: 14),
            ],
            if (counts.isNotEmpty) ...<Widget>[
              _TopicChips(
                total: segments.length,
                counts: counts,
                selected: topicId,
                onSelected: (value) => setState(() => _topicId = value),
              ),
              const SizedBox(height: 14),
            ],
            for (final segment in shown)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 10),
                child: _ExcerptCard(
                  segment: segment,
                  place: excerptPlace(segment, lecture.sourceType),
                  topicName: names[segment.topicId],
                  onPlay: hasRecording
                      ? () => _playFrom(context, segment.start)
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _playFrom(BuildContext context, double seconds) async {
    final isPlaying = await ref
        .read(lecturePlayerProvider(lecture.id))
        .playFrom(seconds);
    if (!isPlaying && context.mounted) {
      showAppSnack(context, AppLocalizations.of(context).recordingUnavailable);
    }
  }
}

/// "All · N" then one chip per topic Model C found, most excerpts first.
class _TopicChips extends StatelessWidget {
  const new({
    required this.total,
    required this.counts,
    required this.selected,
    required this.onSelected,
  });

  final int total;
  final List<LectureTopicCount> counts;
  final int? selected;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.topicFilterLabel,
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            AppChip(
              key: const ValueKey<String>('topic-chip-all'),
              label: l10n.contentAllTopics(total),
              isSelected: selected == null,
              onTap: () => onSelected(null),
            ),
            for (final count in counts) ...<Widget>[
              const SizedBox(width: 8),
              AppChip(
                key: ValueKey<String>('topic-chip-${count.topicId}'),
                label: l10n.topicCountChip(count.name, count.count),
                isSelected: selected == count.topicId,
                onTap: () => onSelected(count.topicId),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One excerpt: its time (tap to play) or slide number, its topic, its text.
class _ExcerptCard extends StatelessWidget {
  const new({
    required this.segment,
    required this.place,
    required this.topicName,
    required this.onPlay,
  });

  final TranscriptSegment segment;
  final ExcerptPlace? place;
  final String? topicName;

  /// Set for recordings: plays from this excerpt's start.
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final where = place;
    final pills = <Widget>[
      if (where != null && onPlay != null)
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: onPlay,
          child: StatusPill(
            label: excerptPlaceLabel(l10n, where),
            color: AppColors.accent,
            icon: Icons.play_arrow_rounded,
          ),
        )
      else if (where != null)
        StatusPill(
          label: excerptPlaceLabel(l10n, where),
          color: AppColors.accent,
          icon: where.kind == ExcerptPlaceKind.page
              ? Icons.description_outlined
              : Icons.slideshow_rounded,
        ),
      if (topicName != null)
        StatusPill(
          label: topicName!,
          color: AppColors.info,
          icon: Icons.sell_outlined,
        ),
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (pills.isNotEmpty) ...<Widget>[
            Wrap(spacing: 8, runSpacing: 6, children: pills),
            const SizedBox(height: 8),
          ],
          Text(segment.text, style: textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Play/pause, a seek slider, the real time and a speed pill for the
/// lecture's own recording.
class _PlayerBar extends ConsumerWidget {
  const new({required this.lectureId, required this.total});

  final int lectureId;

  /// Transcript length in seconds, shown until the real duration loads.
  final double total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(lecturePlayerProvider(lectureId));
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);
    return GlassCard(
      radius: AppRadius.pill,
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      child: StreamBuilder<Duration?>(
        stream: player.durationStream,
        builder: (context, durationSnapshot) {
          final duration = durationSnapshot.data;
          final totalSeconds = duration == null
              ? total
              : duration.inMilliseconds / 1000;
          return StreamBuilder<Duration>(
            stream: player.positionStream,
            builder: (context, positionSnapshot) {
              final seconds =
                  (positionSnapshot.data?.inMilliseconds ?? 0) / 1000;
              return Row(
                children: <Widget>[
                  _PlayButton(player: player, l10n: l10n),
                  const SizedBox(width: 6),
                  Text(formatClock(seconds), style: textTheme.bodySmall),
                  Expanded(
                    child: Slider(
                      value: totalSeconds <= 0
                          ? 0
                          : seconds.clamp(0, totalSeconds),
                      max: totalSeconds <= 0 ? 1 : totalSeconds,
                      activeColor: AppColors.primary,
                      onChanged: totalSeconds <= 0
                          ? null
                          : (value) => unawaited(
                              player.seek(
                                Duration(milliseconds: (value * 1000).round()),
                              ),
                            ),
                    ),
                  ),
                  Text(formatClock(totalSeconds), style: textTheme.bodySmall),
                  const SizedBox(width: 6),
                  _SpeedPill(player: player),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const new({required this.player, required this.l10n});

  final LecturePlayer player;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: player.playingStream,
    builder: (context, snapshot) {
      final isPlaying = snapshot.data ?? false;
      return Material(
        color: AppColors.primaryStrong,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: isPlaying ? l10n.pauseRecording : l10n.playRecording,
          icon: Icon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: Colors.white,
          ),
          onPressed: () async {
            final isLoaded = await player.togglePlay();
            if (!isLoaded && context.mounted) {
              showAppSnack(context, l10n.recordingUnavailable);
            }
          },
        ),
      );
    },
  );
}

class _SpeedPill extends StatelessWidget {
  const new({required this.player});

  final LecturePlayer player;

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
    stream: player.speedStream,
    builder: (context, snapshot) {
      final speed = snapshot.data ?? 1;
      final label = speed == speed.roundToDouble()
          ? '${speed.toInt()}×'
          : '$speed×';
      return InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () => unawaited(player.nextSpeed()),
        child: StatusPill(label: label, color: AppColors.textSecondary),
      );
    },
  );
}

class _ProcessingTracker extends ConsumerStatefulWidget {
  const new({required this.lecture});

  final Lecture lecture;

  @override
  ConsumerState<_ProcessingTracker> createState() => _ProcessingTrackerState();
}

class _ProcessingTrackerState extends ConsumerState<_ProcessingTracker> {
  bool _isRetrying = false;
  bool _isRetryLimitReached = false;

  Future<void> _retry() async {
    final l10n = AppLocalizations.of(context);
    final lectureId = widget.lecture.id;
    setState(() => _isRetrying = true);
    final outcome = await ref
        .read(lectureRetryServiceProvider)
        .retry(lectureId);
    if (!mounted) return;
    setState(() {
      _isRetrying = false;
      _isRetryLimitReached = outcome == LectureRetryOutcome.limitReached;
    });
    switch (outcome) {
      case LectureRetryOutcome.started:
        showAppSnack(context, l10n.lectureRetryStarted);
        ref.invalidate(lectureProvider(lectureId));
      case LectureRetryOutcome.limitReached:
        showAppSnack(context, l10n.lectureRetryLimit);
      case LectureRetryOutcome.failed:
        showAppSnack(context, l10n.lectureRetryError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lecture = widget.lecture;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final stage = lecture.effectiveStage;
    final isAudio = lecture.sourceType == SourceType.audio;
    final readLabel = isAudio ? l10n.stepTranscribe : l10n.stepRead;
    final steps = <(String, LectureStage)>[
      (l10n.stepUploaded, LectureStage.queued),
      (readLabel, LectureStage.reading),
      (l10n.stepTopics, LectureStage.topics),
      (l10n.stepSummary, LectureStage.summary),
    ];
    final current = stage.index;
    final transcribed = lecture.stageProgress;
    final duration = lecture.durationSeconds;
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        if (stage == LectureStage.failed) ...<Widget>[
          InfoBanner(
            title: l10n.processingFailedTitle,
            text: _isRetryLimitReached
                ? l10n.lectureRetryLimit
                : l10n.processingFailedBody,
            color: AppColors.danger,
            icon: Icons.warning_amber_rounded,
          ),
          const SizedBox(height: 12),
          if (!_isRetryLimitReached) ...<Widget>[
            AppButton(
              label: l10n.lectureRetry,
              icon: Icons.refresh_rounded,
              isLoading: _isRetrying,
              onPressed: _isRetrying ? null : () => unawaited(_retry()),
            ),
            const SizedBox(height: 8),
          ],
          AppButton(
            label: l10n.lectureUploadClearer,
            icon: Icons.upload_file_rounded,
            kind: _isRetryLimitReached
                ? AppButtonKind.primary
                : AppButtonKind.ghost,
            onPressed: () => context.push('/upload?course=${lecture.courseId}'),
          ),
        ] else
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (index, (label, step)) in steps.indexed)
                  _StepRow(
                    number: index + 1,
                    label: label,
                    // "Uploaded" is done once the server has the file.
                    isDone: step == LectureStage.queued || current > step.index,
                    isActive:
                        step != LectureStage.queued && current == step.index,
                    detail:
                        step == LectureStage.reading &&
                            isAudio &&
                            current == step.index &&
                            duration != null
                        ? l10n.transcribedOf(
                            formatClock((transcribed ?? 0) * duration),
                            formatClock(duration),
                          )
                        : null,
                  ),
                const SizedBox(height: 8),
                ThinBar(value: lecture.progress ?? 0.05),
                const SizedBox(height: 6),
                Text(
                  l10n.stepOf(current.clamp(1, steps.length), steps.length),
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Text(
          l10n.processingNote,
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: l10n.backToChat,
          kind: AppButtonKind.ghost,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const new({
    required this.number,
    required this.label,
    required this.isDone,
    required this.isActive,
    this.detail,
  });

  final int number;
  final String label;
  final bool isDone;
  final bool isActive;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final Widget leading;
    if (isDone) {
      leading = const CircleAvatar(
        radius: 14,
        backgroundColor: AppColors.success,
        child: Icon(Icons.check_rounded, size: 16, color: AppColors.background),
      );
    } else if (isActive) {
      leading = const SizedBox(
        width: 28,
        height: 28,
        child: Padding(
          padding: EdgeInsetsDirectional.all(4),
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.accent,
          ),
        ),
      );
    } else {
      leading = CircleAvatar(
        radius: 14,
        backgroundColor: AppColors.glassStrong,
        child: Text('$number', style: textTheme.labelMedium),
      );
    }
    return ListTile(
      contentPadding: EdgeInsetsDirectional.zero,
      leading: leading,
      title: Text(
        label,
        style: textTheme.labelLarge?.copyWith(
          color: isDone || isActive ? null : AppColors.textSecondary,
        ),
      ),
      subtitle: detail == null
          ? null
          : Text(
              detail!,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
    );
  }
}
