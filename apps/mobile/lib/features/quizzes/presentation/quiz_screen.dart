import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/theme/illustration.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/quizzes/data/quizzes.dart';
import 'package:study_coach/features/quizzes/domain/models.dart';
import 'package:study_coach/features/quizzes/domain/quiz.dart';

class QuizScreen extends ConsumerWidget {
  const new(this.course, this.id, {super.key});
  final int course;
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = questionsProvider(id);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.quiz),
        actions: const [LanguageButton()],
      ),
      body: PageWidth(
        DataView(
          ref.watch(provider),
          (rows) => rows.isEmpty
              ? SingleChildScrollView(
                  child: Notice(
                    context.t.emptyQuiz,
                    onRetry: () => ref.invalidate(provider),
                  ),
                )
              : _Quiz(course, rows),
          () => ref.invalidate(provider),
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
  @override
  void dispose() {
    quiz.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: quiz,
    builder: (context, _) => quiz.finished
        ? result(context)
        : Column(
            children: [
              Expanded(
                child: ListView(
                  key: ValueKey(quiz.index),
                  padding: gutters,
                  children: [
                    Text(
                      '${context.t.question} \u2066${quiz.index + 1} / ${quiz.questions.length}\u2069',
                      style: context.fonts.titleSmall,
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value:
                          (quiz.index + (quiz.grade == null ? 0 : 1)) /
                          quiz.questions.length,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 24),
                    Text(quiz.question.stem, style: context.fonts.titleLarge),
                    const SizedBox(height: 12),
                    Text(context.t.instruction, style: context.fonts.bodySmall),
                    const SizedBox(height: 16),
                    for (final (i, label) in quiz.question.choices.indexed)
                      choice(context, i, label),
                    if (quiz.sending)
                      LinearProgressIndicator(
                        semanticsLabel: context.t.submitting,
                      ),
                    if (quiz.error != null)
                      Notice(
                        quiz.error!.statusCode == 409
                            ? context.t.conflict
                            : context.t.unsaved,
                        icon: Icons.cloud_off_outlined,
                        onRetry: quiz.error!.statusCode == 409
                            ? null
                            : quiz.send,
                      ),
                  ],
                ),
              ),
              if (quiz.grade != null)
                ActionArea(
                  FilledButton(
                    key: const Key('next'),
                    onPressed: quiz.next,
                    child: Text(quiz.last ? context.t.finish : context.t.next),
                  ),
                ),
            ],
          ),
  );
  Widget choice(BuildContext context, int i, String label) {
    final selected = quiz.selected == i;
    final grade = quiz.grade;
    final color = grade == null
        ? context.colors.primary
        : grade
        ? context.colors.secondary
        : context.colors.error;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Semantics(
        selected: selected,
        button: true,
        child: AnimatedContainer(
          duration: context.motion(155),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected
                ? color.withValues(alpha: .09)
                : context.colors.surface,
            border: Border.all(
              width: 1.5,
              color: selected ? color : context.colors.outlineVariant,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('choice-$i'),
              borderRadius: BorderRadius.circular(18),
              onTap: quiz.selected == null ? () => quiz.answer(i) : null,
              child: Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: Row(
                  children: [
                    Icon(
                      !selected
                          ? Icons.radio_button_off
                          : grade == null
                          ? Icons.radio_button_checked
                          : grade
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: selected ? color : context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: context.fonts.bodyLarge),
                          if (selected && grade != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                grade ? context.t.correct : context.t.wrong,
                                style: context.fonts.titleSmall?.copyWith(
                                  color: color,
                                ),
                              ),
                            ),
                        ],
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

  Widget result(BuildContext context) => ListView(
    padding: gutters,
    children: [
      const Center(child: CoverArt(2, width: 190)),
      Text(
        context.t.complete,
        textAlign: TextAlign.center,
        style: context.fonts.headlineMedium,
      ),
      const SizedBox(height: 20),
      Text(
        '${quiz.correct} / ${quiz.questions.length}',
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        style: context.fonts.headlineLarge?.copyWith(
          fontSize: 48,
          color: context.colors.primary,
        ),
      ),
      Text(context.t.answers, textAlign: TextAlign.center),
      const SizedBox(height: 32),
      FilledButton(
        key: const Key('view-plan'),
        onPressed: () =>
            context.go('/courses/${widget.course}?tab=2&refresh=quiz'),
        child: Text(context.t.viewPlan),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => context.go('/courses/${widget.course}'),
        child: Text(context.t.backCourse),
      ),
    ],
  );
}
