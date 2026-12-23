import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/data/week_plan.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/plan_change_text.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/quiz/data/quiz_progress_store.dart';
import 'package:study_coach/features/quiz/data/quiz_set_repository.dart';
import 'package:study_coach/features/quiz/domain/quiz_progress.dart';
import 'package:study_coach/features/quiz/presentation/explanation_choice.dart';
import 'package:study_coach/features/quiz/presentation/quiz_feedback_card.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Start: choose a topic, a lecture or the whole course, and how many
/// questions (5, 10 or 15).
class QuizStartScreen extends ConsumerStatefulWidget {
  const new({required this.courseId, this.initialTopicId, super.key});

  final int courseId;

  /// Preselected topic, e.g. when the student tapped a topic row.
  final int? initialTopicId;

  @override
  ConsumerState<QuizStartScreen> createState() => _QuizStartScreenState();
}

class _QuizStartScreenState extends ConsumerState<QuizStartScreen> {
  int _count = quizCountChoices.first;
  QuizScope _scope = QuizScope.topic;
  late int? _topicId = widget.initialTopicId;
  int? _lectureId;

  QuizRequest? _request(List<TopicProgress>? topics, List<Lecture> lectures) {
    switch (_scope) {
      case QuizScope.topic:
        final topicId = _topicId ?? topics?.firstOrNull?.topic.id;
        return topicId == null
            ? null
            : QuizRequest(
                scope: QuizScope.topic,
                courseId: widget.courseId,
                topicIds: <int>[topicId],
                count: _count,
              );
      case QuizScope.lecture:
        final lectureId = _lectureId ?? lectures.firstOrNull?.id;
        return lectureId == null
            ? null
            : QuizRequest(
                scope: QuizScope.lecture,
                courseId: widget.courseId,
                lectureId: lectureId,
                count: _count,
              );
      case QuizScope.course:
      case QuizScope.placement:
        return QuizRequest(
          scope: _scope,
          courseId: widget.courseId,
          count: _count,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final course = ref.watch(courseProvider(widget.courseId)).value;
    final topics = ref.watch(topicProgressProvider(widget.courseId)).value;
    final lectures = <Lecture>[
      for (final lecture
          in ref.watch(lecturesProvider(widget.courseId)).value ??
              const <Lecture>[])
        if (lecture.status == LectureStatus.done) lecture,
    ];
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    final request = _request(topics, lectures);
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
                Text(l10n.quizOnLabel, style: textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final (scope, label) in <(QuizScope, String)>[
                      (QuizScope.topic, l10n.quizScopeTopic),
                      (QuizScope.lecture, l10n.quizScopeLecture),
                      (QuizScope.course, l10n.quizScopeCourse),
                    ])
                      AppChip(
                        label: label,
                        isSelected: _scope == scope,
                        onTap: () => setState(() => _scope = scope),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_scope == QuizScope.topic)
                  _TopicChoice(
                    topics: topics ?? const <TopicProgress>[],
                    selected: _topicId ?? topics?.firstOrNull?.topic.id,
                    onChanged: (value) => setState(() => _topicId = value),
                  )
                else if (_scope == QuizScope.lecture)
                  _LectureChoice(
                    lectures: lectures,
                    selected: _lectureId ?? lectures.firstOrNull?.id,
                    onChanged: (value) => setState(() => _lectureId = value),
                  )
                else
                  Text(
                    l10n.courseQuizHint,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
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
                    for (final count in quizCountChoices) ...<Widget>[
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
              onPressed: request == null
                  ? null
                  : () => context.pushReplacement(request.location),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopicChoice extends StatelessWidget {
  const new({
    required this.topics,
    required this.selected,
    required this.onChanged,
  });

  final List<TopicProgress> topics;
  final int? selected;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
      child: RadioGroup<int>(
        groupValue: selected,
        onChanged: onChanged,
        child: Column(
          children: <Widget>[
            for (final row in topics)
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
    );
  }
}

class _LectureChoice extends StatelessWidget {
  const new({
    required this.lectures,
    required this.selected,
    required this.onChanged,
  });

  final List<Lecture> lectures;
  final int? selected;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    if (lectures.isEmpty) {
      return Text(
        l10n.noFinishedLectures,
        style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      );
    }
    return GlassCard(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
      child: RadioGroup<int>(
        groupValue: selected,
        onChanged: onChanged,
        child: Column(
          children: <Widget>[
            for (final lecture in lectures)
              RadioListTile<int>(
                value: lecture.id,
                activeColor: AppColors.primary,
                title: Text(
                  lecture.displayTitle(isArabic: isArabic),
                  style: textTheme.labelLarge,
                ),
              ),
          ],
        ),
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
  const new({required this.request, this.maxQuestions, super.key});

  /// What the quiz asks about: a lecture, topics, the course or placement.
  final QuizRequest request;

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
  int _hintCount = 0;
  final List<_Answer> _answers = <_Answer>[];
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _tick;
  Map<int, double>? _masteryBefore;

  /// The plan's latest change before this quiz (0 for none, null while
  /// loading), so the results show only a change this quiz caused.
  int? _changeBefore;

  /// Saved progress for this quiz, loaded once; applied when the
  /// questions arrive and still fit.
  late final Future<QuizProgress?> _saved = _canSave
      ? ref.read(quizProgressStoreProvider).load(_route)
      : Future<QuizProgress?>.value();
  bool _isRestoreChecked = false;

  /// The questions of a resumed quiz, used instead of a new sample.
  List<QuizQuestion>? _savedRows;

  /// The questions being asked, kept for saving progress.
  List<QuizQuestion> _rows = const <QuizQuestion>[];

  /// Short watch sessions (a length cap) are not kept for later.
  bool get _canSave => widget.maxQuestions == null;

  /// Whether the quiz is one lecture's full, fixed list of questions.
  bool get _isLectureList =>
      widget.request.scope == QuizScope.lecture &&
      widget.request.count == null &&
      widget.request.lectureId != null;

  /// The route that opens this quiz again, also its key on the phone.
  String get _route {
    final request = widget.request;
    if (!_isLectureList) {
      return request.location;
    }
    final courseId = request.courseId;
    return courseId == null
        ? '/quiz/${request.lectureId}'
        : '/quiz/${request.lectureId}?course=$courseId';
  }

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

  int _courseId(Lecture? lecture) =>
      widget.request.courseId ?? lecture?.courseId ?? 1;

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
          hintCount: _hintCount,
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
    final lectureId = widget.request.lectureId;
    final lecture = lectureId == null
        ? null
        : ref.read(lectureProvider(lectureId)).value;
    return QuizProgress(
      route: _route,
      title: _historyTitle(lecture),
      questions: _rows,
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
    if (!_canSave) {
      return;
    }
    final store = ref.read(quizProgressStoreProvider);
    if (_answers.isEmpty || _answers.length >= _rows.length) {
      await store.clear(_route);
    } else {
      await store.save(_progress());
    }
    ref.invalidate(unfinishedQuizzesProvider);
  }

  Future<void> _clearProgress() async {
    if (!_canSave) {
      return;
    }
    await ref.read(quizProgressStoreProvider).clear(_route);
    ref.invalidate(unfinishedQuizzesProvider);
  }

  /// Puts back a saved quiz: its questions, the answers so far, the next
  /// question and the time spent. A lecture whose questions changed since
  /// (processed again) starts over.
  Future<void> _restore(List<QuizQuestion> rows) async {
    final saved = await _saved;
    if (!mounted || saved == null || _answers.isNotEmpty) {
      return;
    }
    final loadedIds = <int>[for (final row in rows) row.id];
    if (_isLectureList && !_sameIds(saved.questionIds, loadedIds)) {
      await _clearProgress();
      return;
    }
    setState(() {
      _savedRows = saved.questions;
      for (final (index, answer) in saved.answers.indexed) {
        _answers.add(
          _Answer(
            saved.questions[index],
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

  static bool _sameIds(List<int> a, List<int> b) =>
      a.length == b.length && a.indexed.every((e) => b[e.$1] == e.$2);

  /// Starts again from question 1. A sampled quiz draws new questions; a
  /// lecture's stays the same.
  void _startOver() {
    unawaited(_clearProgress());
    ref.invalidate(quizSetProvider(widget.request));
    setState(() {
      _index = 0;
      _selected = null;
      _result = null;
      _resumedAt = null;
      _savedRows = null;
      _hintCount = 0;
      _answers.clear();
      _masteryBefore = null;
      // Read again once the new quiz loads, so the results show only a
      // plan change this quiz caused.
      _changeBefore = null;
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
      // The plan is rebuilt once, for the whole quiz, so its reason names it.
      ref.invalidate(weekPlanProvider);
      unawaited(
        ref
            .read(profileSyncProvider)
            .finishQuiz(
              QuizRecord(
                courseId: _courseId(lecture),
                title: _historyTitle(lecture),
                correct: _answers.where((a) => a.result.isCorrect).length,
                total: _answers.length,
                finishedAt: DateTime.now(),
              ),
              elapsed: _elapsed,
              lectureId: widget.request.lectureId,
            ),
      );
    }
    setState(() {
      _index++;
      _selected = null;
      _result = null;
      _resumedAt = null;
      _hintCount = 0;
    });
  }

  /// The quiz's name in the quiz history, in English as before.
  String _historyTitle(Lecture? lecture) {
    if (lecture != null) {
      return lecture.title;
    }
    final course = ref.read(courseProvider(_courseId(lecture))).value;
    return course?.name ?? '';
  }

  /// The header: the lecture, the topic, the course, or "Placement quiz".
  String _title(AppLocalizations l10n, Lecture? lecture) {
    final isArabic = isArabicContext(context);
    if (lecture != null) {
      return l10n.quizOf(lecture.displayTitle(isArabic: isArabic));
    }
    final courseId = _courseId(lecture);
    final course = ref.watch(courseProvider(courseId)).value;
    final courseName = course?.displayName(isArabic: isArabic) ?? '';
    switch (widget.request.scope) {
      case QuizScope.placement:
        return l10n.placementQuiz;
      case QuizScope.course:
        return l10n.courseQuizOf(courseName);
      case QuizScope.topic:
        final topics =
            ref.watch(topicsProvider(courseId)).value ?? const <Topic>[];
        final names = <String>[
          for (final topic in topics)
            if (widget.request.topicIds.contains(topic.id))
              topic.displayName(isArabic: isArabic),
        ];
        return names.isEmpty ? l10n.quiz : l10n.quizOf(names.join('، '));
      case QuizScope.lecture:
        return l10n.quiz;
    }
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
    final quiz = ref.watch(quizSetProvider(widget.request));
    final lectureId = widget.request.lectureId;
    final lecture = lectureId == null
        ? null
        : ref.watch(lectureProvider(lectureId)).value;
    final courseId = _courseId(lecture);
    final mastery = ref.watch(masteryProvider(courseId)).value;
    _masteryBefore ??= mastery;
    final week = ref.watch(weekPlanProvider);
    if (_changeBefore == null && _index == 0 && week.hasValue) {
      _changeBefore = week.value?.change?.id ?? 0;
    }
    return AppScaffold(
      body: quiz.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          onRetry: () => ref.invalidate(quizSetProvider(widget.request)),
        ),
        data: (set) {
          final max = widget.maxQuestions;
          final all = set.questions;
          var rows = max == null || max >= all.length
              ? all
              : all.take(max).toList();
          if (!_isRestoreChecked) {
            _isRestoreChecked = true;
            unawaited(_restore(rows));
          }
          final savedRows = _savedRows;
          if (savedRows != null) {
            rows = savedRows;
          }
          if (rows.isEmpty) {
            return _EmptyQuiz(courseId: courseId);
          }
          _rows = rows;
          if (_index >= rows.length) {
            return _QuizResults(
              answers: _answers,
              courseId: courseId,
              masteryBefore: _masteryBefore ?? const <int, double>{},
              changeBefore: _changeBefore,
              onRetake: _startOver,
            );
          }
          return _buildQuestion(
            context,
            rows,
            lecture,
            l10n,
            shortNote: _index == 0 && set.isShort && max == null
                ? l10n.quizShortNote(rows.length)
                : null,
          );
        },
      ),
    );
  }

  Widget _buildQuestion(
    BuildContext context,
    List<QuizQuestion> rows,
    Lecture? lecture,
    AppLocalizations l10n, {
    String? shortNote,
  }) {
    final question = rows[_index];
    final result = _result;
    final textTheme = Theme.of(context).textTheme;
    final elapsed = _elapsed.inSeconds.toDouble();
    final resumedAt = _resumedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ScreenHeader(
          title: _title(l10n, lecture),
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
        if (ref.watch(connectivityProvider).isOffline)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
            child: InfoBanner(
              color: AppColors.warning,
              icon: Icons.wifi_off_rounded,
              title: l10n.quizOfflineTitle,
              text: l10n.quizOfflineBody,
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
              if (shortNote != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  shortNote,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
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
              if (result != null)
                QuizFeedbackCard(result: result, question: question),
              // Explanations come from the server: not for an answer that
              // waits on the phone.
              if (result != null && !result.isSaved)
                ExplanationChoice(
                  questionId: question.id,
                  // A stored explanation is already shown above; the server
                  // may still ask which of two explanations is clearer.
                  showSingle: result.explanation == null,
                ),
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
                      onPressed: () {
                        setState(() => _hintCount++);
                        showAppSnack(context, question.hint ?? l10n.hintText);
                      },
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

/// The topic or course has no questions yet: they come from lectures.
class _EmptyQuiz extends StatelessWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: <Widget>[
        ScreenHeader(title: l10n.quiz),
        Expanded(
          child: EmptyState(
            icon: Icons.quiz_outlined,
            title: l10n.quizEmptyTitle,
            body: l10n.quizEmptyBody,
            action: AppButton(
              label: l10n.uploadLecture,
              icon: Icons.upload_rounded,
              isExpanded: false,
              onPressed: () =>
                  context.pushReplacement('/upload?course=$courseId'),
            ),
          ),
        ),
      ],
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
    required this.changeBefore,
    required this.onRetake,
  });

  final List<_Answer> answers;
  final int courseId;
  final Map<int, double> masteryBefore;
  final int? changeBefore;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final correct = answers.where((answer) => answer.result.isCorrect).length;
    final saved = answers.where((answer) => answer.result.isSaved).length;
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
              if (saved > 0) ...<Widget>[
                Text(
                  l10n.quizSavedCount(saved),
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.warning,
                  ),
                ),
                const SizedBox(height: 6),
              ],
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
        _PlanChangeBanner(changeBefore: changeBefore),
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
                      if (answer.result.isSaved)
                        StatusPill(
                          label: l10n.savedOnPhone,
                          color: AppColors.warning,
                          icon: Icons.cloud_upload_outlined,
                        )
                      else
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
                      color: answer.result.isSaved
                          ? AppColors.textSecondary
                          : answer.result.isCorrect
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

/// "Plan updated: you got 2/5 in Deadlocks, so we added 15 min…" when this
/// quiz changed the plan, else "your plan stays the same".
class _PlanChangeBanner extends ConsumerWidget {
  const new({required this.changeBefore});

  final int? changeBefore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final week = ref.watch(weekPlanProvider);
    if (week.isLoading || week.hasError || !week.hasValue) {
      return const SizedBox.shrink();
    }
    final plan = week.requireValue;
    final change = plan.change;
    final text = change == null || change.id == (changeBefore ?? 0)
        ? null
        : planChangeTextFor(context, ref, change, today: plan.today);
    return InfoBanner(
      title: text == null ? null : l10n.planUpdatedTitle,
      text: text ?? l10n.planNoChangeAfterQuiz,
      icon: Icons.sync_rounded,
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
