import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/courses/data/topic_detail_repository.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// One topic of a course: the student's level now, how it changed over
/// their tries, a button to practise it, and what the lectures say about it.
class TopicDetailScreen extends ConsumerWidget {
  const new({required this.courseId, required this.topicId, super.key});

  final int courseId;
  final int topicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(topicDetailProvider((courseId, topicId)));
    return AppScaffold(
      body: detail.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          onRetry: () =>
              ref.invalidate(topicDetailProvider((courseId, topicId))),
        ),
        data: (value) => Column(
          children: <Widget>[
            ScreenHeader(
              title: value.topic.displayName(
                isArabic: isArabicContext(context),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 96),
                children: <Widget>[
                  _LevelCard(detail: value),
                  const SizedBox(height: 16),
                  AppButton(
                    label: l10n.topicPractice,
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => context.push(
                      '/quiz/start?course=$courseId&topic=$topicId',
                    ),
                  ),
                  SectionTitle(l10n.topicQuotesTitle),
                  if (value.quotes.isEmpty)
                    Text(
                      l10n.topicNoQuotes,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary),
                    )
                  else
                    for (final quote in value.quotes) _QuoteCard(quote: quote),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const new({required this.detail});

  final TopicDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final mastery = detail.mastery;
    final color = masteryColor(mastery);
    return GlassCard(
      padding: const EdgeInsetsDirectional.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.topicLevelNow,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            mastery == null ? '—' : '${(mastery * 100).round()}%',
            style: textTheme.displayMedium?.copyWith(color: color),
          ),
          if (detail.hasChange) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              l10n.topicChangeLine(
                (detail.changeFrom! * 100).round(),
                (detail.changeTo! * 100).round(),
                detail.attempts,
              ),
              key: const ValueKey<String>('topic-change'),
              style: textTheme.labelLarge,
            ),
            Text(
              l10n.topicCorrectLine(detail.correct, detail.attempts),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (detail.history.length >= 2)
            SizedBox(
              height: 72,
              width: double.infinity,
              child: CustomPaint(
                painter: _HistoryPainter(
                  <double>[for (final p in detail.history) p.mastery],
                  color,
                  isRtl: Directionality.of(context) == TextDirection.rtl,
                ),
              ),
            )
          else
            Text(
              detail.attempts == 0 ? l10n.topicNoTries : l10n.topicFewTries,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Mastery over the tries, 0 % at the bottom, 100 % at the top, drawn in
/// reading order (right to left in Arabic).
class _HistoryPainter extends CustomPainter {
  const new(this.values, this.color, {required this.isRtl});

  final List<double> values;
  final Color color;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = AppColors.textMuted.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      guide,
    );
    final step = size.width / (values.length - 1);
    final path = Path();
    for (final (i, value) in values.indexed) {
      final x = isRtl ? size.width - i * step : i * step;
      final point = Offset(x, size.height * (1 - value.clamp(0, 1)));
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_HistoryPainter old) =>
      old.color != color || old.values != values || old.isRtl != isRtl;
}

class _QuoteCard extends StatelessWidget {
  const new({required this.quote});

  final TopicQuote quote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final startS = quote.startS;
    final slideNo = quote.slideNo;
    final where = startS != null
        ? formatClock(startS)
        : slideNo != null
        ? l10n.chatQuoteSlide(slideNo)
        : null;
    final source = <String>[
      if (quote.lectureTitle.isNotEmpty) quote.lectureTitle,
      ?where,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10),
      child: GlassCard(
        onTap: () => context.push('/lectures/${quote.lectureId}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('“${quote.text}”', style: textTheme.bodyMedium),
            if (source.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                source,
                style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
