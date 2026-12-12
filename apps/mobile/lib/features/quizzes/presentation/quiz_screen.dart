import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/quizzes/data/quizzes.dart';
import 'package:study_coach/features/quizzes/domain/models.dart';
import 'package:study_coach/features/quizzes/domain/quiz.dart';
import 'package:study_coach/features/quizzes/presentation/completion_badge.dart';
import 'package:study_coach/features/study_plan/data/plan.dart';

// The lecture language can differ from the language of the controls.
TextDirection _direction(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr;

class QuizScreen extends ConsumerWidget {
  const new(this.course, this.id, {super.key});
  final int course;
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = questionsProvider(id);
    final rows = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.quiz),
        actions: const [LanguageButton()],
      ),
      body: PageWidth(
        rows.hasValue && rows.requireValue.isNotEmpty
            ? _Quiz(course, rows.requireValue)
            : SingleChildScrollView(
                child: DataView(
                  rows,
                  (_) => Notice(
                    context.t.emptyQuiz,
                    onRetry: () => ref.invalidate(provider),
                  ),
                  () => ref.invalidate(provider),
                ),
              ),
      ),
    );
  }
}

class _Quiz extends ConsumerStatefulWidget {
  const new(this.course, this.questions);
  final int course;
  final List<Question> questions;
  @override
  ConsumerState<_Quiz> createState() => _QuizState();
}

class _QuizState extends ConsumerState<_Quiz> {
  late final quiz = QuizController(
    ref.read(apiClientProvider),
    widget.questions,
  );
  // Keep this run's server responses only until the student leaves the quiz.
  final answers = <({String choice, bool correct})>[];

  void _advance() {
    if (quiz.grade == null || quiz.finished) return;
    answers.add((
      choice: quiz.question.choices[quiz.selected!],
      correct: quiz.grade!,
    ));
    quiz.next();
  }

  @override
  void dispose() {
    quiz.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: quiz,
    builder: (context, _) {
      final t = context.t;
      if (quiz.finished) return _result(context);
      return Column(
        children: [
          Expanded(
            child: ListView(
              key: ValueKey(quiz.index),
              padding: gutters,
              children: [
                _Prompt(quiz),
                const SizedBox(height: 22),
                if (quiz.grade == null)
                  Text(
                    quiz.sending ? t.submitting : t.instruction,
                    style: context.fonts.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  )
                else
                  _Feedback(correct: quiz.grade!),
                const SizedBox(height: 14),
                for (final (i, label) in quiz.question.choices.indexed) ...[
                  _Choice(quiz: quiz, index: i, label: label),
                  if (quiz.selected == i && quiz.error != null)
                    Notice(
                      quiz.error!.statusCode == 409 ? t.conflict : t.unsaved,
                      icon: Icons.cloud_off_outlined,
                      onRetry: quiz.error!.statusCode == 409 ? null : quiz.send,
                    ),
                ],
              ],
            ),
          ),
          if (quiz.grade != null)
            ActionArea(
              FilledButton.icon(
                key: const Key('next'),
                onPressed: _advance,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                label: Text(
                  quiz.last ? t.finish : t.next,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _result(BuildContext context) {
    final t = context.t;
    return ListView(
      padding: gutters,
      children: [
        Container(
          decoration: BoxDecoration(
            color: context.colors.brightness == Brightness.dark
                ? context.colors.surfaceContainerHighest
                : const Color(0xffe8e7ff),
            borderRadius: BorderRadius.circular(28),
          ),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 24),
          child: Column(
            children: [
              const CompletionBadge(),
              const SizedBox(height: 10),
              Semantics(
                header: true,
                child: Text(
                  t.complete,
                  textAlign: TextAlign.center,
                  style: context.fonts.headlineMedium,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${quiz.correct} / ${quiz.questions.length}',
                  textDirection: TextDirection.ltr,
                  style: context.fonts.headlineLarge?.copyWith(
                    fontSize: 48,
                    color: context.colors.primary,
                    height: 1.25,
                  ),
                ),
              ),
              Text(
                t.answers,
                textAlign: TextAlign.center,
                style: context.fonts.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('view-plan'),
          onPressed: () {
            ref.invalidate(planProvider(widget.course));
            context.go('/courses/${widget.course}?tab=2&refresh=quiz');
          },
          icon: const Icon(Icons.event_note_rounded),
          label: Text(t.viewPlan, textAlign: TextAlign.center),
        ),
        TextButton(
          onPressed: () => context.go('/courses/${widget.course}'),
          child: Text(t.backCourse, textAlign: TextAlign.center),
        ),
        const SizedBox(height: 16),
        Text(t.answerReview, style: context.fonts.titleLarge),
        const SizedBox(height: 8),
        for (final (i, result) in answers.indexed)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  quiz.questions[i].stem,
                  textDirection: _direction(quiz.questions[i].stem),
                  style: context.fonts.titleMedium,
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      result.correct
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      semanticLabel: result.correct ? t.correct : t.wrong,
                      color: result.correct
                          ? context.colors.secondary
                          : context.colors.error,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        result.choice,
                        textDirection: _direction(result.choice),
                        textAlign: context.arabic
                            ? TextAlign.right
                            : TextAlign.left,
                        style: context.fonts.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(),
              ],
            ),
          ),
      ],
    );
  }
}

class _Prompt extends StatelessWidget {
  const new(this.quiz);
  final QuizController quiz;

  @override
  Widget build(BuildContext context) {
    final step = quiz.index + 1;
    final total = quiz.questions.length;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: Ink.navy,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(22, 21, 22, 25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt_rounded, color: Ink.sun, size: 24),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${context.t.question} \u2066$step / $total\u2069',
                    style: context.fonts.titleSmall?.copyWith(color: Ink.sun),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                quiz.question.stem,
                textDirection: _direction(quiz.question.stem),
                style: context.fonts.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontSize: 24,
                  height: 1.45,
                ),
              ),
            ),
            if (total > 1) ...[
              const SizedBox(height: 22),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: step / total,
                  backgroundColor: Colors.white.withValues(alpha: .22),
                  color: Ink.sun,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Feedback extends StatelessWidget {
  const new({required this.correct});
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final color = correct ? context.colors.secondary : context.colors.error;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(
            correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              correct ? context.t.correct : context.t.wrong,
              style: context.fonts.titleMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const new({required this.quiz, required this.index, required this.label});
  final QuizController quiz;
  final int index;
  final String label;

  @override
  Widget build(BuildContext context) {
    final selected = quiz.selected == index;
    final letters = context.t.answerLetters;
    final grade = selected ? quiz.grade : null;
    final palette = context.colors;
    final color = switch (grade) {
      true => palette.secondary,
      false => palette.error,
      null => palette.primary,
    };
    final rounding = BorderRadius.circular(18);
    final dark = palette.brightness == Brightness.dark;
    final base = dark ? palette.surfaceContainerLow : Colors.white;
    final fill = selected
        ? Color.alphaBlend(color.withValues(alpha: .1), base)
        : base;
    final duration = context.motion(185);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Semantics(
        selected: selected,
        button: true,
        child: AnimatedContainer(
          duration: duration,
          decoration: BoxDecoration(
            borderRadius: rounding,
            color: fill,
            border: Border.all(
              width: 1.5,
              color: selected ? color : palette.outlineVariant,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('choice-$index'),
              borderRadius: rounding,
              onTap: quiz.selected == null ? () => quiz.answer(index) : null,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 15, 16, 15),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      alignment: AlignmentDirectional.center,
                      padding: const EdgeInsetsDirectional.all(6),
                      constraints: const BoxConstraints(
                        minHeight: 36,
                        minWidth: 36,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? color
                            : palette.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AnimatedSwitcher(
                        duration: duration,
                        switchInCurve: Curves.easeOutBack,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: grade != null
                            ? Icon(
                                grade
                                    ? Icons.check_rounded
                                    : Icons.close_rounded,
                                color: dark ? Ink.navy : Colors.white,
                                size: 22,
                              )
                            : selected && quiz.sending
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: palette.onPrimary,
                                  semanticsLabel: context.t.submitting,
                                ),
                              )
                            : Text(
                                index < letters.length
                                    ? letters[index]
                                    : '${index + 1}',
                                style: context.fonts.titleSmall?.copyWith(
                                  color: selected
                                      ? palette.onPrimary
                                      : palette.onSurface,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        label,
                        textDirection: _direction(label),
                        textAlign: context.arabic
                            ? TextAlign.right
                            : TextAlign.left,
                        style: context.fonts.bodyLarge?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
