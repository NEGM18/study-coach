import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/audio/lecture_player.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Where a quiz source is in its lecture: `27:15` for a recording, `slide 12`
/// for slides, null when neither is known.
String? sourcePlace(AppLocalizations l10n, QuizSource source) {
  final startS = source.startS;
  if (startS != null) {
    return formatClock(startS);
  }
  final slideNo = source.slideNo;
  return slideNo == null ? null : l10n.chatQuoteSlide(slideNo);
}

/// "Lecture 6 · 27:15": the lecture and the place in it.
String sourceLabel(AppLocalizations l10n, QuizSource source) =>
    <String>[source.lectureTitle, ?sourcePlace(l10n, source)].join(' · ');

/// Right or wrong, then why, then the exact lecture part to read again
/// (App screens quiz/Correct and quiz/Wrong; App Preview screen 4).
///
/// Questions written before explanations and sources existed keep the old
/// generic line, and the on-demand explanation below fills in the "why".
class QuizFeedbackCard extends StatelessWidget {
  const new({required this.result, required this.question, super.key});

  final AnswerResult result;
  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final correctIndex = result.correctIndex;
    final correctText =
        correctIndex == null ||
            correctIndex < 0 ||
            correctIndex >= question.choices.length
        ? null
        : question.choices[correctIndex];
    final explanation = result.explanation;
    final source = result.source;
    if (result.isSaved) {
      // No connection: the answer waits on the phone, not graded yet.
      return InfoBanner(
        color: AppColors.warning,
        icon: Icons.cloud_upload_outlined,
        title: l10n.answerSavedTitle,
        text: l10n.answerSavedBody,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InfoBanner(
          color: result.isCorrect ? AppColors.success : AppColors.danger,
          icon: result.isCorrect ? Icons.check_rounded : Icons.close_rounded,
          title: result.isCorrect
              ? l10n.correctFeedback
              : correctText == null
              ? l10n.wrongFeedback
              : l10n.wrongWithAnswer(correctText),
          text:
              explanation ??
              (source == null ? l10n.feedbackSource : l10n.quizSourceBelow),
        ),
        if (source != null) ...<Widget>[
          const SizedBox(height: 10),
          QuizSourceCard(source: source),
        ],
      ],
    );
  }
}

/// "Read this part · Lecture 6 · 27:15" with the quote. Tapping opens the
/// lecture at that moment; a recording can also be played from here.
class QuizSourceCard extends ConsumerWidget {
  const new({required this.source, super.key});

  final QuizSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final startS = source.startS;
    return GlassCard(
      padding: const EdgeInsetsDirectional.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            key: const ValueKey<String>('quiz-source-open'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => context.push(source.route),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(
                      Icons.menu_book_rounded,
                      size: 16,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.quizReadThisPart(sourceLabel(l10n, source)),
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
                if (source.text.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    source.text,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (source.hasAudio && startS != null) ...<Widget>[
            const SizedBox(height: 8),
            _PlayFromButton(lectureId: source.lectureId, startS: startS),
          ],
        ],
      ),
    );
  }
}

class _PlayFromButton extends ConsumerWidget {
  const new({required this.lectureId, required this.startS});

  final int lectureId;
  final double startS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final player = ref.watch(lecturePlayerProvider(lectureId));
    return StreamBuilder<bool>(
      stream: player.playingStream,
      builder: (context, playing) {
        final isPlaying = playing.data ?? false;
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: isPlaying
                ? l10n.pauseRecording
                : l10n.chatPlayFrom(formatClock(startS)),
            isSmall: true,
            kind: AppButtonKind.ghost,
            icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            onPressed: () async {
              final isOk = isPlaying
                  ? await player.togglePlay()
                  : await player.playFrom(startS);
              if (!isOk && context.mounted) {
                showAppSnack(context, l10n.recordingUnavailable);
              }
            },
          ),
        );
      },
    );
  }
}
