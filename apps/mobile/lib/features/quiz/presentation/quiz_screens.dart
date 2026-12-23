import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/quiz/data/quiz_progress_store.dart';
import 'package:study_coach/features/quiz/domain/quiz_progress.dart';
import 'package:study_coach/features/quiz/presentation/explanation_choice.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The lecture a course quiz draws from: the newest finished lecture of the
/// course, else the sample lecture so the flow always has questions.
final FutureProviderFamily<int, int> quizLectureProvider =
    FutureProvider.family<int, int>((ref, courseId) async {
      final lecture = await ref.watch(latestLectureProvider(courseId).future);
      return lecture?.id ?? demoLectureId;
    });

/// Start: choose topic or lecture and how many questions.
class QuizStartScreen extends ConsumerStatefulWidget {
  const new({required this.courseId, super.key});

  final int courseId;

  @override
  ConsumerState<QuizStartScreen> createState() => _QuizStartScreenState();
}

class _QuizStartScreenState extends ConsumerState<QuizStartScreen> {
  int _count = 5;
  int? _topicId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final course = ref.watch(courseProvider(widget.courseId)).value;
    final topics = ref.watch(topicProgressProvider(widget.courseId)).value;
    final lectureId = ref.watch(quizLectureProvider(widget.courseId)).value;
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.newQuiz),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 20),
              children: <Widget>[
                Text(l10n.courseLabel, style: textTheme.labelLarge),
                const SizedBox(height: 8),
                GlassCard(
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.menu_book_rounded, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        course?.displayName(isArabic: isArabic) ?? '',
                        style: textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(l10n.topicLabel, style: textTheme.labelLarge),
                const SizedBox(height: 8),
                GlassCard(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                  child: RadioGroup<int>(
                    groupValue: _topicId ?? topics?.first.topic.id,
                    onChanged: (value) => setState(() => _topicId = value),
                    child: Column(
                      children: <Widget>[
                        for (final row in topics ?? const <TopicProgress>[])
                          RadioListTile<int>(
                            value: row.topic.id,
                            activeColor: AppColors.primary,
                            title: Text(
                              row.topic.displayName(isArabic: isArabic),
                              style: textTheme.labelLarge,
                            ),
                            secondary: Text(
                              row.mastery == null
                                  ? l10n.levelNotStarted
                                  : percent(row.mastery ?? 0),
                              style: textTheme.bodySmall?.copyWith(
                                color: masteryColor(row.mastery),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Text(l10n.questionCount, style: textTheme.labelLarge),
                    const Spacer(),
                    Text(
                      l10n.aboutMinutes(_count + 3),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    for (final count in <int>[5, 10, 15]) ...<Widget>[
                      AppChip(
                        label: '$count',
                        isSelected: _count == count,
                        onTap: () => setState(() => _count = count),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: AppButton(
              label: l10n.startQuiz,
              icon: Icons.play_arrow_rounded,
              onPressed: lectureId == null
                  ? null
                  : () => context.pushReplacement(
                      '/quiz/$lectureId?course=${widget.courseId}',
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Answer {
  const new(this.question, this.selected, this.result);

  final QuizQuestion question;
  final int selected;
  final AnswerResult result;
}

/// Question → feedback → next, then the results.
class QuizScreen extends ConsumerStatefulWidget {
  const new({
    required this.lectureId,
    this.courseId,
    this.maxQuestions,
    super.key,
  });

  final int lectureId;
  final int? courseId;

  /// Caps the quiz length, e.g. 3 questions for a 2-minute watch session.
  final int? maxQuestions;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  int _index = 0;
  int? _selected;
  AnswerResult? _result;
  bool _isSubmitting = false;
  final List<_Answer> _answers = <_Answer>[];
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _tick;
  Map<int, double>? _masteryBefore;

  /// Saved progress for this lecture, loaded once; applied when the
  /// questions arrive and still fit.
  late final Future<QuizProgress?> _saved = ref
      .read(quizProgressStoreProvider)
      .load(widget.lectureId);
  bool _isRestoreChecked = false;

  /// Time spent before a save and exit, added to the clock after resuming.
  Duration _elapsedBefore = Duration.zero;

  /// Question number the quiz was resumed at, for the banner; null otherwise.
  int? _resumedAt;

  Duration get _elapsed => _elapsedBefore + _clock.elapsed;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  int _courseId(Lecture? lecture) => widget.courseId ?? lecture?.courseId ?? 1;

  Future<void> _confirm(QuizQuestion question) async {
    final selected = _selected;
    if (selected == null || _isSubmitting) {
      return;
    }
    setState(() => _isSubmitting = true);
    final result = await ref
        .read(quizServiceProvider)
        .submit(
          question: question,
          selectedIndex: selected,
          attemptOrder: _index + 1,
        );
    if (!mounted) {
      return;
    }
    setState(() {
      _isSubmitting = false;
      _result = result;
      _answers.add(_Answer(question, selected, result));
    });
    // Saved after every answer, so even a closed app resumes here.
    unawaited(_saveProgress());
  }

  QuizProgress _progress() {
    final lecture = ref.read(lectureProvider(widget.lectureId)).value;
    final total = ref.read(questionsProvider(widget.lectureId)).value?.length;
    final max = widget.maxQuestions;
    return QuizProgress(
      lectureId: widget.lectureId,
      courseId: widget.courseId ?? lecture?.courseId,
      maxQuestions: max,
      lectureTitle: lecture?.title ?? '',
      questionCount: max == null || total == null
          ? total ?? 0
          : (max < total ? max : total),
      nextIndex: _answers.length,
      answers: <SavedAnswer>[
        for (final answer in _answers)
          SavedAnswer(
            questionId: answer.question.id,
            selected: answer.selected,
            isCorrect: answer.result.isCorrect,
            correctIndex: answer.result.correctIndex,
          ),
      ],
      elapsed: _elapsed,
      savedAt: DateTime.now(),
    );
  }

  Future<void> _saveProgress() async {
    final store = ref.read(quizProgressStoreProvider);
    if (_answers.isEmpty) {
      await store.clear(widget.lectureId);
    } else {
      await store.save(_progress());
    }
    ref.invalidate(unfinishedQuizzesProvider);
  }

  Future<void> _clearProgress() async {
    await ref.read(quizProgressStoreProvider).clear(widget.lectureId);
    ref.invalidate(unfinishedQuizzesProvider);
  }

  /// Puts back a saved quiz: the answers so far, the next question and the
  /// time spent. Ignored when the lecture's questions changed since.
  Future<void> _restore(List<QuizQuestion> rows) async {
    final saved = await _saved;
    if (!mounted || saved == null || _answers.isNotEmpty) {
      return;
    }
    if (!saved.fits(<int>[for (final row in rows) row.id])) {
      await _clearProgress();
      return;
    }
    setState(() {
      for (final (index, answer) in saved.answers.indexed) {
        _answers.add(
          _Answer(
            rows[index],
            answer.selected,
            AnswerResult(
              isCorrect: answer.isCorrect,
              correctIndex: answer.correctIndex,
            ),
          ),
        );
      }
      _index = saved.nextIndex;
      _elapsedBefore = saved.elapsed;
      _resumedAt = saved.nextIndex + 1;
      _clock
        ..reset()
        ..start();
    });
  }

  void _startOver() {
    unawaited(_clearProgress());
    setState(() {
      _index = 0;
      _selected = null;
      _result = null;
      _resumedAt = null;
      _answers.clear();
      _elapsedBefore = Duration.zero;
      _clock
        ..reset()
        ..start();
    });
  }

  void _next(List<QuizQuestion> questions, Lecture? lecture) {
    if (_index + 1 >= questions.length) {
      _tick?.cancel();
      _clock.stop();
      unawaited(_clearProgress());
      unawaited(
        ref
            .read(profileSyncProvider)
            .finishQuiz(
              QuizRecord(
                courseId: _courseId(lecture),
                title: lecture?.title ?? '',
                correct: _answers.where((a) => a.result.isCorrect).length,
                total: _answers.length,
                finishedAt: DateTime.now(),
              ),
              elapsed: _elapsed,
              lectureId: lecture?.id,
            ),
      );
    }
    setState(() {
      _index++;
      _selected = null;
      _result = null;
      _resumedAt = null;
    });
  }

  Future<void> _confirmLeave() async {
    final l10n = AppLocalizations.of(context);
    final shouldLeave = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.glassStrong,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.leaveQuizTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.leaveQuizBody(_answers.length),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: l10n.continueQuiz,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: l10n.saveAndExit,
              kind: AppButtonKind.ghost,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if ((shouldLeave ?? false) && mounted) {
      await _saveProgress();
      if (!mounted) {
        return;
      }
      if (_answers.isNotEmpty) {
        showAppSnack(
          context,
          AppLocalizations.of(context).quizSavedForLater(_answers.length + 1),
        );
      }
      context.canPop() ? context.pop() : context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final questions = ref.watch(questionsProvider(widget.lectureId));
    final lecture = ref.watch(lectureProvider(widget.lectureId)).value;
    final courseId = _courseId(lecture);
    final mastery = ref.watch(masteryProvider(courseId)).value;
    _masteryBefore ??= mastery;
    return AppScaffold(
      body: questions.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          onRetry: () => ref.invalidate(questionsProvider(widget.lectureId)),
        ),
        data: (all) {
          final max = widget.maxQuestions;
          final rows = max == null || max >= all.length
              ? all
              : all.take(max).toList();
          if (!_isRestoreChecked) {
            _isRestoreChecked = true;
            unawaited(_restore(rows));
          }
          if (_index >= rows.length) {
            return _QuizResults(
              answers: _answers,
              courseId: courseId,
              masteryBefore: _masteryBefore ?? const <int, double>{},
              onRetake: _startOver,
            );
          }
          return _buildQuestion(context, rows, lecture, l10n);
        },
      ),
    );
  }

  Widget _buildQuestion(
    BuildContext context,
    List<QuizQuestion> rows,
    Lecture? lecture,
    AppLocalizations l10n,
  ) {
    final question = rows[_index];
    final result = _result;
    final textTheme = Theme.of(context).textTheme;
    final elapsed = _elapsed.inSeconds.toDouble();
    final resumedAt = _resumedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ScreenHeader(
          title: lecture == null
              ? l10n.quiz
              : l10n.quizOf(
                  lecture.displayTitle(isArabic: isArabicContext(context)),
                ),
          backIcon: Icons.close_rounded,
          onBack: _confirmLeave,
          trailing: Row(
            children: <Widget>[
              const Icon(
                Icons.timer_outlined,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(formatClock(elapsed), style: textTheme.bodySmall),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.questionOf(_index + 1, rows.length),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              ThinBar(value: (_index + 1) / rows.length, height: 4),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.all(20),
            children: <Widget>[
              if (resumedAt != null) ...<Widget>[
                _ResumedBanner(
                  questionNumber: resumedAt,
                  total: rows.length,
                  onStartOver: _startOver,
                ),
                const SizedBox(height: 14),
              ],
              Text(question.stem, style: textTheme.titleLarge),
              if (question.answerCheck != AnswerCheck.unchecked) ...<Widget>[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AnswerCheckMarker(question: question),
                ),
              ],
              const SizedBox(height: 18),
              for (final (index, choice) in question.choices.indexed)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: ChoiceTile(
                    letter: String.fromCharCode(65 + index),
                    text: choice,
                    state: choiceStateFor(index, _selected, result),
                    onTap: result == null
                        ? () => setState(() => _selected = index)
                        : null,
                  ),
                ),
              if (result != null) _Feedback(result: result, question: question),
              if (result != null) ExplanationChoice(questionId: question.id),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.all(20),
          child: result == null
              ? Row(
                  children: <Widget>[
                    AppButton(
                      label: l10n.hint,
                      kind: AppButtonKind.ghost,
                      isExpanded: false,
                      icon: Icons.lightbulb_outline_rounded,
                      onPressed: () => showAppSnack(context, l10n.hintText),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        label: l10n.confirmAnswer,
                        isLoading: _isSubmitting,
                        onPressed: _selected == null
                            ? null
                            : () => _confirm(question),
                      ),
                    ),
                  ],
                )
              : AppButton(
                  label: _index + 1 >= rows.length
                      ? l10n.seeResult
                      : l10n.nextQuestion,
                  onPressed: () => _next(rows, lecture),
                ),
        ),
      ],
    );
  }
}

class _Feedback extends StatelessWidget {
  const new({required this.result, required this.question});

  final AnswerResult result;
  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final correctIndex = result.correctIndex;
    final correctText = correctIndex == null
        ? null
        : question.choices[correctIndex];
    return InfoBanner(
      color: result.isCorrect ? AppColors.success : AppColors.danger,
      icon: result.isCorrect ? Icons.check_rounded : Icons.close_rounded,
      title: result.isCorrect
          ? l10n.correctFeedback
          : correctText == null
          ? l10n.wrongFeedback
          : l10n.wrongWithAnswer(correctText),
      text: l10n.feedbackSource,
    );
  }
}

/// "Picked up where you left off: question 3 of 5", with a way to start over.
class _ResumedBanner extends StatelessWidget {
  const new({
    required this.questionNumber,
    required this.total,
    required this.onStartOver,
  });

  final int questionNumber;
  final int total;
  final VoidCallback onStartOver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InfoBanner(
          icon: Icons.history_rounded,
          title: l10n.quizResumedTitle,
          text: l10n.quizResumedBody(questionNumber, total),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: onStartOver,
            child: Text(l10n.quizStartOver),
          ),
        ),
      ],
    );
  }
}

class _QuizResults extends ConsumerWidget {
  const new({
    required this.answers,
    required this.courseId,
    required this.masteryBefore,
    required this.onRetake,
  });

  final List<_Answer> answers;
  final int courseId;
  final Map<int, double> masteryBefore;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final correct = answers.where((answer) => answer.result.isCorrect).length;
    final total = answers.isEmpty ? 1 : answers.length;
    final topicIds = answers.map((answer) => answer.question.topicId).toSet();
    final after = ref.watch(masteryProvider(courseId)).value ?? masteryBefore;
    final topics = ref.watch(topicsProvider(courseId)).value ?? const <Topic>[];
    final isArabic = isArabicContext(context);
    String topicName(int id) {
      for (final topic in topics) {
        if (topic.id == id) {
          return topic.displayName(isArabic: isArabic);
        }
      }
      return '';
    }

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 24),
      children: <Widget>[
        ScreenHeader(title: l10n.result, onBack: () => context.go('/')),
        GlassCard(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            children: <Widget>[
              ProgressRing(
                value: correct / total,
                size: 150,
                stroke: 12,
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '$correct/${answers.length}',
                      style: textTheme.displayMedium,
                    ),
                    Text(
                      l10n.correctAnswersShort,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                correct == answers.length
                    ? l10n.resultPerfect
                    : l10n.resultImproved,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SectionTitle(l10n.masteryChange),
        GlassCard(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Column(
            children: <Widget>[
              for (final topicId in topicIds)
                _MasteryDelta(
                  name: topicName(topicId),
                  before: masteryBefore[topicId],
                  after: after[topicId],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        InfoBanner(
          title: l10n.planUpdatedTitle,
          text: l10n.planUpdatedAfterQuiz,
          icon: Icons.sync_rounded,
        ),
        SectionTitle(l10n.reviewAnswers),
        for (final (index, answer) in answers.indexed)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        l10n.questionNumber(index + 1),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      StatusPill(
                        label: answer.result.isCorrect
                            ? l10n.correctLabel
                            : l10n.wrongLabel,
                        color: answer.result.isCorrect
                            ? AppColors.success
                            : AppColors.danger,
                        icon: answer.result.isCorrect
                            ? Icons.check_rounded
                            : Icons.close_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(answer.question.stem, style: textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(
                    '${l10n.yourAnswer}: ${answer.question.choices[answer.selected]}',
                    style: textTheme.bodySmall?.copyWith(
                      color: answer.result.isCorrect
                          ? AppColors.success
                          : AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        AppButton(label: l10n.backToChat, onPressed: () => context.go('/')),
        const SizedBox(height: 10),
        AppButton(
          label: l10n.anotherQuiz,
          kind: AppButtonKind.ghost,
          icon: Icons.refresh_rounded,
          onPressed: onRetake,
        ),
      ],
    );
  }
}

class _MasteryDelta extends StatelessWidget {
  const new({required this.name, required this.before, required this.after});

  final String name;
  final double? before;
  final double? after;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final from = before;
    final to = after;
    final delta = from == null || to == null
        ? null
        : ((to - from) * 100).round();
    return ListTile(
      title: Text(name, style: textTheme.labelLarge),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            from == null ? '—' : percent(from),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.arrow_forward_rounded,
            size: 14,
            color: AppColors.textMuted,
          ),
          const SizedBox(width: 4),
          Text(
            to == null ? '—' : percent(to),
            style: textTheme.labelLarge?.copyWith(color: masteryColor(to)),
          ),
          if (delta != null) ...<Widget>[
            const SizedBox(width: 8),
            StatusPill(
              label: delta >= 0 ? '+$delta' : '$delta',
              color: delta >= 0 ? AppColors.success : AppColors.danger,
            ),
          ],
        ],
      ),
    );
  }
}

/// Small marker under the stem: how sure the server is of the answer key
/// (self-consistency check). Nothing is shown for unchecked questions.
class AnswerCheckMarker extends StatelessWidget {
  const new({required this.question, super.key});

  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (question.answerCheck) {
      AnswerCheck.unchecked => const SizedBox.shrink(),
      AnswerCheck.agreed => StatusPill(
        label: l10n.answerKeyChecked,
        color: AppColors.success,
        icon: Icons.verified_outlined,
      ),
      AnswerCheck.mostlyAgreed => StatusPill(
        label: l10n.answerKeyMostlyAgreed(
          percent(question.answerAgreement ?? 0),
        ),
        color: AppColors.warning,
        icon: Icons.info_outline_rounded,
      ),
    };
  }
}
