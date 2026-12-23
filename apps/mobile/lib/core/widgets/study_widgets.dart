import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/lecture_topics.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Study cards shared by the chat and the screens (plan, readiness, quiz).

bool isArabicContext(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar';

String actionLabel(AppLocalizations l10n, PlanAction action) =>
    switch (action) {
      PlanAction.assess => l10n.actionAssess,
      PlanAction.practice => l10n.actionPractice,
      PlanAction.review => l10n.actionReview,
    };

IconData actionIcon(PlanAction action) => switch (action) {
  PlanAction.assess => Icons.checklist_rounded,
  PlanAction.practice => Icons.track_changes_rounded,
  PlanAction.review => Icons.style_rounded,
};

IconData sourceIcon(SourceType type) => switch (type) {
  SourceType.audio => Icons.graphic_eq_rounded,
  SourceType.slides => Icons.slideshow_rounded,
  SourceType.pdf => Icons.description_outlined,
};

IconData courseIcon(int courseId) => switch (courseId % 4) {
  1 => Icons.account_tree_outlined,
  2 => Icons.settings_outlined,
  3 => Icons.auto_awesome_outlined,
  _ => Icons.developer_board_rounded,
};

String planTaskKey(int courseId, PlanItem item) =>
    planTaskKeyFor(courseId, item);

class CardHeader extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: AppColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        ?trailing,
      ],
    );
  }
}

/// One checkable study-plan task.
class PlanTaskTile extends ConsumerWidget {
  const new({
    required this.courseId,
    required this.item,
    required this.title,
    required this.subtitle,
    super.key,
  });

  final int courseId;
  final PlanItem item;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final key = planTaskKey(courseId, item);
    final isDone = ref.watch(
      sessionProvider.select((state) => state.doneTaskKeys.contains(key)),
    );
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => ref.read(profileSyncProvider).toggleTask(courseId, item),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
        child: Row(
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: isDone ? AppColors.success : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: isDone ? AppColors.success : AppColors.textMuted,
                  width: 1.5,
                ),
              ),
              child: isDone
                  ? const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppColors.background,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            IconTile(icon: actionIcon(item.action), size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: textTheme.labelLarge?.copyWith(
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      color: isDone
                          ? AppColors.textMuted
                          : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              l10n.minutesShort(item.minutes),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's plan card shown in the chat.
class PlanCard extends ConsumerWidget {
  const new({
    required this.courseId,
    required this.courseName,
    required this.items,
    required this.topicNames,
    super.key,
  });

  final int courseId;
  final String courseName;
  final List<PlanItem> items;
  final Map<int, String> topicNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final done = ref.watch(sessionProvider).doneTaskKeys;
    final doneCount = items
        .where((item) => done.contains(planTaskKey(courseId, item)))
        .length;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CardHeader(
            icon: Icons.calendar_today_rounded,
            title: l10n.todayPlan,
            trailing: StatusPill(
              label: '$doneCount/${items.length}',
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in items)
            PlanTaskTile(
              courseId: courseId,
              item: item,
              title: topicNames[item.topicId] ?? '',
              subtitle: '$courseName · ${actionLabel(l10n, item.action)}',
            ),
          const SizedBox(height: 10),
          AppButton(
            label: l10n.openPlan,
            kind: AppButtonKind.ghost,
            isSmall: true,
            icon: Icons.calendar_month_rounded,
            onPressed: () => context.push('/plan'),
          ),
        ],
      ),
    );
  }
}

/// Readiness ring card. A null score shows "No score yet".
class ReadinessCard extends StatelessWidget {
  const new({
    required this.courseId,
    required this.courseName,
    required this.readiness,
    required this.daysLeft,
    super.key,
  });

  final int courseId;
  final String courseName;
  final Readiness readiness;
  final int? daysLeft;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasScore = readiness.hasScore;
    final days = daysLeft;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.readinessOf(courseName),
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasScore
                          ? l10n.basedOnTopics(
                              readiness.assessedTopicCount,
                              readiness.topicCount,
                            )
                          : l10n.noScoreYet,
                      style: textTheme.bodySmall?.copyWith(
                        color: hasScore
                            ? AppColors.textSecondary
                            : AppColors.warning,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ThinBar(value: readiness.coverage, height: 5),
                    if (days != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.event_rounded,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.examInDays(days),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ProgressRing(value: readiness.score, size: 88),
            ],
          ),
          const SizedBox(height: 14),
          if (hasScore)
            AppButton(
              label: l10n.seeDetails,
              kind: AppButtonKind.ghost,
              isSmall: true,
              icon: Icons.insights_rounded,
              onPressed: () => context.push('/progress?course=$courseId'),
            )
          else
            AppButton(
              label: l10n.placementQuiz,
              isSmall: true,
              icon: Icons.checklist_rounded,
              onPressed: () => context.push(placementQuizLocation(courseId)),
            ),
        ],
      ),
    );
  }
}

/// A quoted line with its source reference.
class QuoteBlock extends StatelessWidget {
  const new({required this.text, required this.source, super.key});

  final String text;
  final String source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Icon(
          Icons.format_quote_rounded,
          size: 18,
          color: AppColors.accent,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('«$text»', style: textTheme.bodyMedium),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.link_rounded,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${l10n.source} · $source',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum ChoiceState { idle, selected, correct, wrong }

ChoiceState choiceStateFor(int index, int? selected, AnswerResult? result) {
  // An answer saved offline isn't graded yet: keep it marked as picked.
  if (result == null || result.isSaved) {
    return selected == index ? ChoiceState.selected : ChoiceState.idle;
  }
  if (result.correctIndex == index || (result.isCorrect && selected == index)) {
    return ChoiceState.correct;
  }
  if (selected == index) {
    return ChoiceState.wrong;
  }
  return ChoiceState.idle;
}

/// One answer option (A, B, C, D).
/// "12:40" for a recording, "Slide 4" or "Page 4" for slides and PDFs.
String excerptPlaceLabel(AppLocalizations l10n, ExcerptPlace place) =>
    switch (place.kind) {
      ExcerptPlaceKind.time => formatClock(place.seconds),
      ExcerptPlaceKind.slide => l10n.slideNumber(place.number),
      ExcerptPlaceKind.page => l10n.pageNumber(place.number),
    };

/// A summary point with its source: where in the lecture it comes from and
/// the topic Model C tagged there, as in "12:40 · Deadlocks".
class SummaryQuote extends ConsumerWidget {
  const new({required this.lecture, required this.point, super.key});

  final Lecture lecture;
  final SummaryPoint point;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final segments =
        ref.watch(transcriptProvider(lecture.id)).value ??
        const <TranscriptSegment>[];
    final topics =
        ref.watch(topicsProvider(lecture.courseId)).value ?? const <Topic>[];
    final source = summarySource(
      point,
      segments,
      lecture.sourceType,
      topicNames(topics, isArabic: isArabicContext(context)),
    );
    final place = source?.place;
    final label = source == null
        ? point.chunkId
        : <String>[
            if (place != null) excerptPlaceLabel(l10n, place),
            ?source.topicName,
          ].join(' · ');
    return QuoteBlock(text: point.text, source: label);
  }
}

class ChoiceTile extends StatelessWidget {
  const new({
    required this.letter,
    required this.text,
    required this.state,
    required this.onTap,
    super.key,
  });

  final String letter;
  final String text;
  final ChoiceState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = switch (state) {
      ChoiceState.idle => AppColors.glassBorder,
      ChoiceState.selected => AppColors.primary,
      ChoiceState.correct => AppColors.success,
      ChoiceState.wrong => AppColors.danger,
    };
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      radius: AppRadius.md,
      borderColor: color,
      color: state == ChoiceState.idle
          ? AppColors.glass
          : color.withValues(alpha: 0.12),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x1FFFFFFF),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(letter, style: textTheme.labelLarge),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: textTheme.bodyMedium)),
          if (state == ChoiceState.correct)
            StatusPill(
              label: l10n.correctLabel,
              color: AppColors.success,
              icon: Icons.check_rounded,
            ),
          if (state == ChoiceState.wrong)
            StatusPill(
              label: l10n.yourAnswer,
              color: AppColors.danger,
              icon: Icons.close_rounded,
            ),
        ],
      ),
    );
  }
}

/// Lecture processing status as a colored pill.
class LectureStatusPill extends StatelessWidget {
  const new({required this.status, super.key});

  final LectureStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (status) {
      LectureStatus.done => StatusPill(
        label: l10n.statusReady,
        color: AppColors.success,
        icon: Icons.check_rounded,
      ),
      LectureStatus.processing => StatusPill(
        label: l10n.statusProcessing,
        color: AppColors.warning,
        icon: Icons.schedule_rounded,
      ),
      LectureStatus.pending => StatusPill(
        label: l10n.statusPending,
        color: AppColors.info,
        icon: Icons.hourglass_top_rounded,
      ),
      LectureStatus.failed => StatusPill(
        label: l10n.statusFailed,
        color: AppColors.danger,
        icon: Icons.warning_amber_rounded,
      ),
    };
  }
}
