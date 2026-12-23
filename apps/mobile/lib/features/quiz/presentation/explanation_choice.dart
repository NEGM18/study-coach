import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/quiz/data/explanations_repository.dart';
import 'package:study_coach/features/quiz/domain/answer_explanation.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Quiz feedback, under the right/wrong banner (App Preview doc, screen 7).
///
/// Shows why the right answer is right. Sometimes the server sends two
/// explanations in different styles and asks "Which explanation is clearer?";
/// the tap is stored as a preference pair and shapes how later explanations
/// and the coach's answers are written. Shows nothing if no explanation could
/// be written, so a slow or missing backend never blocks the quiz.
class ExplanationChoice extends ConsumerStatefulWidget {
  const new({required this.questionId, this.showSingle = true, super.key});

  final int questionId;

  /// False when the "why" is already on screen (written with the question):
  /// then only the "Which explanation is clearer?" choice is shown.
  final bool showSingle;

  @override
  ConsumerState<ExplanationChoice> createState() => _ExplanationChoiceState();
}

class _ExplanationChoiceState extends ConsumerState<ExplanationChoice> {
  int? _chosenId;
  bool _isSaving = false;

  Future<void> _pick(
    AnswerExplanation explanation,
    ExplanationOption chosen,
  ) async {
    if (_chosenId != null || _isSaving) {
      return;
    }
    final rejected = explanation.options.firstWhere((o) => o.id != chosen.id);
    setState(() {
      _isSaving = true;
      _chosenId = chosen.id;
    });
    try {
      await ref
          .read(explanationsRepositoryProvider)
          .recordPick(
            questionId: widget.questionId,
            chosenId: chosen.id,
            rejectedId: rejected.id,
          );
      if (mounted) {
        setState(() => _isSaving = false);
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
        _chosenId = null;
      });
      showAppSnack(context, AppLocalizations.of(context).clearerSaveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = isArabicContext(context) ? 'ar' : 'en';
    final explanation = ref.watch(
      answerExplanationProvider((widget.questionId, lang)),
    );
    return explanation.when(
      loading: () => const _Loading(),
      error: (_, _) => const SizedBox.shrink(),
      data: (value) {
        if (value.isEmpty ||
            (!value.isAskingPreference && !widget.showSingle)) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsetsDirectional.only(top: 14),
          child: value.isAskingPreference
              ? _buildChoice(context, value)
              : _buildSingle(context, value),
        );
      },
    );
  }

  Widget _buildSingle(BuildContext context, AnswerExplanation value) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final source = sourceLine(l10n, value);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.explanationWhy, style: textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(value.options.first.text, style: textTheme.bodyMedium),
          if (source != null) ...<Widget>[
            const SizedBox(height: 8),
            _SourceText(source),
          ],
        ],
      ),
    );
  }

  Widget _buildChoice(BuildContext context, AnswerExplanation value) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final source = sourceLine(l10n, value);
    final chosenId = _chosenId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.clearerQuestion, style: textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final option in value.options)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: _OptionCard(
              option: option,
              isChosen: chosenId == option.id,
              isDimmed: chosenId != null && chosenId != option.id,
            ),
          ),
        if (chosenId == null)
          Row(
            children: <Widget>[
              for (final (index, option) in value.options.indexed) ...<Widget>[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    key: ValueKey<String>('pick-${option.label}'),
                    label: l10n.clearerPick(option.label ?? ''),
                    kind: AppButtonKind.ghost,
                    isSmall: true,
                    onPressed: () => _pick(value, option),
                  ),
                ),
              ],
            ],
          )
        else
          Row(
            children: <Widget>[
              if (_isSaving)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppColors.success,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.clearerThanks,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        if (source != null) ...<Widget>[
          const SizedBox(height: 10),
          _SourceText(source),
        ],
      ],
    );
  }
}

/// "Both from Lecture 8, slide 6" for a pair, "From …" for one explanation.
String? sourceLine(AppLocalizations l10n, AnswerExplanation value) {
  final lecture = value.lectureTitle;
  if (lecture == null || lecture.isEmpty) {
    return null;
  }
  final slide = value.slideNo;
  if (value.isAskingPreference) {
    return slide == null
        ? l10n.explanationSourceBothNoSlide(lecture)
        : l10n.explanationSourceBoth(lecture, slide);
  }
  return slide == null
      ? l10n.explanationSourceOneNoSlide(lecture)
      : l10n.explanationSourceOne(lecture, slide);
}

class _OptionCard extends StatelessWidget {
  const new({
    required this.option,
    required this.isChosen,
    required this.isDimmed,
  });

  final ExplanationOption option;
  final bool isChosen;
  final bool isDimmed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: isDimmed ? 0.55 : 1,
      child: GlassCard(
        borderColor: isChosen ? AppColors.primary : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(option.label ?? '', style: textTheme.titleMedium),
            const SizedBox(width: 12),
            Expanded(child: Text(option.text, style: textTheme.bodyMedium)),
            if (isChosen)
              const Padding(
                padding: EdgeInsetsDirectional.only(start: 8),
                child: Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SourceText extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.textMuted),
    );
  }
}

class _Loading extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 14),
      child: Row(
        children: <Widget>[
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(
            AppLocalizations.of(context).explanationLoading,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
