import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Lecture: Summary and Content tabs, plus quick starts for cards and quiz.
class LectureScreen extends ConsumerWidget {
  const new({required this.lectureId, super.key});

  final int lectureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lecture = ref.watch(lectureProvider(lectureId));
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: lecture.when(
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
                        _ContentTab(lectureId: value.id),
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
                child: QuoteBlock(text: point.text, source: point.chunkId),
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
                  label: l10n.cardsCount(8),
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

class _ContentTab extends ConsumerWidget {
  const new({required this.lectureId});

  final int lectureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transcript = ref.watch(transcriptProvider(lectureId));
    final textTheme = Theme.of(context).textTheme;
    return transcript.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorView(
        onRetry: () => ref.invalidate(transcriptProvider(lectureId)),
      ),
      data: (segments) => ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
        children: <Widget>[
          _PlayerBar(total: segments.isEmpty ? 0 : segments.last.end),
          const SizedBox(height: 14),
          for (final segment in segments)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    StatusPill(
                      label: formatClock(segment.start),
                      color: AppColors.accent,
                      icon: Icons.play_arrow_rounded,
                    ),
                    const SizedBox(height: 8),
                    Text(segment.text, style: textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayerBar extends StatelessWidget {
  const new({required this.total});

  final double total;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      radius: AppRadius.pill,
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryStrong,
            ),
            child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Text('00:00', style: textTheme.bodySmall),
          const SizedBox(width: 10),
          const Expanded(child: ThinBar(value: 0.3, height: 4)),
          const SizedBox(width: 10),
          Text(formatClock(total), style: textTheme.bodySmall),
          const SizedBox(width: 10),
          const StatusPill(label: '1.5×', color: AppColors.textSecondary),
        ],
      ),
    );
  }
}

class _ProcessingTracker extends StatelessWidget {
  const new({required this.lecture});

  final Lecture lecture;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isFailed = lecture.status == LectureStatus.failed;
    final steps = <(String, bool)>[
      (l10n.stepUploaded, true),
      (l10n.stepRead, lecture.status == LectureStatus.processing),
      (l10n.stepTopics, false),
      (l10n.stepSummary, false),
    ];
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        if (isFailed)
          InfoBanner(
            title: l10n.processingFailedTitle,
            text: l10n.processingFailedBody,
            color: AppColors.danger,
            icon: Icons.warning_amber_rounded,
          )
        else
          GlassCard(
            child: Column(
              children: <Widget>[
                for (final (index, (label, isDone)) in steps.indexed)
                  ListTile(
                    contentPadding: EdgeInsetsDirectional.zero,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: isDone
                          ? AppColors.success
                          : AppColors.glassStrong,
                      child: isDone
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: AppColors.background,
                            )
                          : Text('${index + 1}', style: textTheme.labelMedium),
                    ),
                    title: Text(label, style: textTheme.labelLarge),
                  ),
                const ThinBar(value: 0.45),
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
