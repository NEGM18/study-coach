import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/quiz/data/quiz_progress_store.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Quizzes left with "Save and exit", each with a Continue button that opens
/// it at the next question. Shows nothing when there are none.
class UnfinishedQuizzes extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(unfinishedQuizzesProvider).value ?? const [];
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionTitle(l10n.unfinishedQuizzes),
        GlassCard(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Column(
            children: <Widget>[
              for (final progress in rows)
                ListTile(
                  leading: const IconTile(
                    icon: Icons.pause_circle_outline_rounded,
                    size: 34,
                  ),
                  title: Text(
                    progress.lectureTitle.isEmpty
                        ? l10n.quiz
                        : progress.lectureTitle,
                    style: textTheme.labelLarge,
                  ),
                  subtitle: Text(
                    l10n.quizResumedBody(
                      progress.nextIndex + 1,
                      progress.questionCount,
                    ),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  trailing: AppButton(
                    label: l10n.continueQuiz,
                    isSmall: true,
                    isExpanded: false,
                    onPressed: () => context.push(progress.route),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
