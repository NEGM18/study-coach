import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/audio/lecture_player.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/core/widgets/usage_limit_notice.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Coach reply: the intro sentence plus the rich card for the message's reply kind.
class CoachReply extends StatelessWidget {
  const new({required this.message, super.key});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final courseId = message.courseId ?? 1;
    return switch (message.reply) {
      CoachReplyKind.plan => _PlanReply(courseId: courseId),
      CoachReplyKind.readiness => _ReadinessReply(courseId: courseId),
      CoachReplyKind.weakTopics => _WeakTopicsReply(courseId: courseId),
      CoachReplyKind.summary => _SummaryReply(courseId: courseId),
      CoachReplyKind.quiz => _QuizReply(courseId: courseId),
      CoachReplyKind.flashcards => _FlashcardsReply(courseId: courseId),
      CoachReplyKind.upload => const _UploadReply(),
      CoachReplyKind.grounded || null => _answerOrQuote(courseId),
    };
  }

  Widget _answerOrQuote(int courseId) {
    final answer = message.answer;
    final limit = message.usageLimit;
    if (answer == null && limit != null) {
      return UsageLimitNotice(limit: limit);
    }
    if (answer == null) {
      return const _CoachOfflineReply();
    }
    return _AnswerReply(
      answer: answer,
      lectureId: message.lectureId,
      isGrounded: message.isGrounded,
      quotes: message.quotes,
    );
  }
}

/// The coach's answer. When the lectures cover the question it comes with
/// the teacher's own words, each playable from the moment it was said;
/// otherwise a note says the answer is not from the student's lectures.
class _AnswerReply extends StatelessWidget {
  const new({
    required this.answer,
    required this.isGrounded,
    required this.quotes,
    this.lectureId,
  });

  final String answer;
  final int? lectureId;
  final bool isGrounded;
  final List<ChatQuote> quotes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final id = lectureId;
    return _ReplyColumn(
      text: answer,
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (isGrounded && quotes.isNotEmpty) ...<Widget>[
            Text(
              l10n.chatFromLectures,
              style: textTheme.labelMedium?.copyWith(color: AppColors.accent),
            ),
            for (final quote in quotes) ...<Widget>[
              const SizedBox(height: 8),
              _LectureQuoteCard(quote: quote),
            ],
          ] else
            Text(
              l10n.chatNotFromLectures,
              style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          if (id != null) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.openLecture,
                kind: AppButtonKind.ghost,
                isSmall: true,
                icon: Icons.chevron_left_rounded,
                onPressed: () => context.push('/lectures/$id'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One of the teacher's lines, with where it is from and, for a recording,
/// a button that plays it from the moment the teacher says it.
class _LectureQuoteCard extends StatelessWidget {
  const new({required this.quote});

  final ChatQuote quote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final startS = quote.startS;
    final slideNo = quote.slideNo;
    final where = startS != null
        ? formatClock(startS)
        : slideNo != null
        ? l10n.chatQuoteSlide(slideNo)
        : null;
    return GlassCard(
      padding: const EdgeInsetsDirectional.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          QuoteBlock(
            text: quote.text,
            source: <String>[quote.lectureTitle, ?where].join(' · '),
          ),
          if (quote.hasAudio && startS != null) ...<Widget>[
            const SizedBox(height: 8),
            _QuotePlayButton(lectureId: quote.lectureId, startS: startS),
          ],
        ],
      ),
    );
  }
}

/// Plays the lecture recording from [startS], or pauses it while it plays.
///
/// Watching the player keeps it alive while the card is on screen; it is
/// stopped and released once no card or lecture screen shows that lecture.
class _QuotePlayButton extends ConsumerWidget {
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

/// Coach text with the small coach mark.
class CoachText extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const AppLogo(size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _ReplyColumn extends StatelessWidget {
  const new({required this.text, this.card});

  final String text;
  final Widget? card;

  @override
  Widget build(BuildContext context) {
    final body = card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CoachText(text),
        if (body != null) ...<Widget>[const SizedBox(height: 12), body],
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsetsDirectional.all(16),
    child: LinearProgressIndicator(),
  );
}

class _PlanReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final plan = ref.watch(studyPlanProvider(courseId)).value;
    final topics = ref.watch(topicsProvider(courseId)).value;
    final course = ref.watch(courseProvider(courseId)).value;
    if (plan == null || topics == null) {
      return const _Loading();
    }
    final isArabic = isArabicContext(context);
    final items = plan.take(3).toList();
    final names = <int, String>{
      for (final topic in topics)
        topic.id: topic.displayName(isArabic: isArabic),
    };
    if (items.isEmpty) {
      return _ReplyColumn(text: l10n.replyPlanEmpty);
    }
    final minutes = items.fold<int>(0, (sum, item) => sum + item.minutes);
    return _ReplyColumn(
      text: l10n.replyPlan(
        items.length,
        minutes,
        names[items.first.topicId] ?? '',
      ),
      card: PlanCard(
        courseId: courseId,
        courseName: course?.displayName(isArabic: isArabic) ?? '',
        items: items,
        topicNames: names,
      ),
    );
  }
}

class _ReadinessReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final readiness = ref.watch(readinessProvider(courseId)).value;
    final course = ref.watch(courseProvider(courseId)).value;
    final days = ref.watch(sessionProvider).daysUntilExam(courseId);
    if (readiness == null) {
      return const _Loading();
    }
    final name = course?.displayName(isArabic: isArabicContext(context)) ?? '';
    final score = readiness.score;
    final text = score == null
        ? l10n.replyReadinessNone(name)
        : l10n.replyReadiness(
            name,
            percent(score),
            days ?? 0,
            readiness.topicCount - readiness.assessedTopicCount,
          );
    return _ReplyColumn(
      text: text,
      card: ReadinessCard(
        courseId: courseId,
        courseName: name,
        readiness: readiness,
        daysLeft: days,
      ),
    );
  }
}

class _WeakTopicsReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final progress = ref.watch(topicProgressProvider(courseId)).value;
    if (progress == null) {
      return const _Loading();
    }
    final assessed = progress.where((row) => row.mastery != null).toList();
    if (assessed.isEmpty) {
      return _ReplyColumn(
        text: l10n.replyWeakNone,
        card: AppButton(
          label: l10n.placementQuiz,
          icon: Icons.checklist_rounded,
          onPressed: () => context.push(placementQuizLocation(courseId)),
        ),
      );
    }
    final weakest = assessed.take(3).toList();
    final isArabic = isArabicContext(context);
    return _ReplyColumn(
      text: l10n.replyWeak(weakest.length),
      card: GlassCard(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: CardHeader(
                icon: Icons.track_changes_rounded,
                title: l10n.weakestTopics(weakest.length),
              ),
            ),
            for (final row in weakest)
              MasteryRow(
                name: row.topic.displayName(isArabic: isArabic),
                mastery: row.mastery,
              ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
              child: AppButton(
                label: l10n.practiceThem,
                icon: Icons.checklist_rounded,
                onPressed: () => context.push(
                  QuizRequest(
                    scope: QuizScope.topic,
                    courseId: courseId,
                    topicIds: <int>[for (final row in weakest) row.topic.id],
                    count: quizCountChoices[1],
                  ).location,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lecture = ref.watch(latestLectureProvider(courseId));
    if (lecture.isLoading) {
      return const _Loading();
    }
    final value = lecture.value;
    if (value == null) {
      return _ReplyColumn(text: l10n.replyNoLecture);
    }
    final summary = ref.watch(summaryProvider(value.id)).value;
    if (summary == null) {
      return const _Loading();
    }
    final textTheme = Theme.of(context).textTheme;
    return _ReplyColumn(
      text: l10n.replySummary,
      card: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconTile(icon: sourceIcon(value.sourceType)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    value.displayTitle(isArabic: isArabicContext(context)),
                    style: textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            for (final point in summary.take(3)) ...<Widget>[
              QuoteBlock(text: point.text, source: point.chunkId),
              const SizedBox(height: 12),
            ],
            AppButton(
              label: l10n.openLecture,
              kind: AppButtonKind.ghost,
              isSmall: true,
              icon: Icons.chevron_left_rounded,
              onPressed: () => context.push('/lectures/${value.id}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lecture = ref.watch(latestLectureProvider(courseId));
    if (lecture.isLoading) {
      return const _Loading();
    }
    final value = lecture.value;
    if (value == null) {
      return _ReplyColumn(text: l10n.replyNoLecture);
    }
    final questions = ref.watch(questionsProvider(value.id)).value;
    if (questions == null) {
      return const _Loading();
    }
    if (questions.isEmpty) {
      return _ReplyColumn(text: l10n.replyNoLecture);
    }
    return _ReplyColumn(
      text: l10n.replyQuiz,
      card: InlineQuizCard(
        courseId: courseId,
        lectureId: value.id,
        question: questions.first,
        total: questions.length,
      ),
    );
  }
}

class InlineQuizCard extends ConsumerStatefulWidget {
  const new({
    required this.courseId,
    required this.lectureId,
    required this.question,
    required this.total,
    super.key,
  });

  final int courseId;
  final int lectureId;
  final QuizQuestion question;
  final int total;

  @override
  ConsumerState<InlineQuizCard> createState() => _InlineQuizCardState();
}

class _InlineQuizCardState extends ConsumerState<InlineQuizCard> {
  int? _selected;
  AnswerResult? _result;

  Future<void> _answer(int index) async {
    if (_selected != null) {
      return;
    }
    setState(() => _selected = index);
    final result = await ref
        .read(quizServiceProvider)
        .submit(
          question: widget.question,
          selectedIndex: index,
          attemptOrder: 1,
        );
    if (mounted) {
      setState(() => _result = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final result = _result;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.questionOf(1, widget.total),
            style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Text(widget.question.stem, style: textTheme.titleMedium),
          const SizedBox(height: 12),
          for (final (index, choice) in widget.question.choices.indexed)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: ChoiceTile(
                letter: String.fromCharCode(65 + index),
                text: choice,
                state: choiceStateFor(index, _selected, result),
                onTap: () => _answer(index),
              ),
            ),
          if (result != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              result.isCorrect ? l10n.correctFeedback : l10n.wrongFeedback,
              style: textTheme.labelLarge?.copyWith(
                color: result.isCorrect ? AppColors.success : AppColors.danger,
              ),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: l10n.continueQuiz,
              isSmall: true,
              icon: Icons.play_arrow_rounded,
              onPressed: () => context.push('/quiz/${widget.lectureId}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _FlashcardsReply extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lecture = ref.watch(latestLectureProvider(courseId));
    if (lecture.isLoading) {
      return const _Loading();
    }
    final value = lecture.value;
    if (value == null) {
      return _ReplyColumn(text: l10n.replyNoLecture);
    }
    return _ReplyColumn(
      text: l10n.replyFlashcards,
      card: GlassCard(
        onTap: () => context.push('/flashcards/${value.id}'),
        padding: const EdgeInsetsDirectional.all(24),
        color: const Color(0x268B5CF6),
        child: Column(
          children: <Widget>[
            StatusPill(
              label: value.displayTitle(isArabic: isArabicContext(context)),
              color: AppColors.accent,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.flashcardTeaser,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            AppButton(
              label: l10n.startCards,
              isSmall: true,
              isExpanded: false,
              icon: Icons.style_rounded,
              onPressed: () => context.push('/flashcards/${value.id}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadReply extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _ReplyColumn(
      text: l10n.replyUpload,
      card: AppButton(
        label: l10n.uploadLecture,
        icon: Icons.upload_rounded,
        onPressed: () => context.push('/upload'),
      ),
    );
  }
}

/// No answer came back from the coach. Says so plainly instead of quoting a
/// lecture line that may have nothing to do with the question.
class _CoachOfflineReply extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) =>
      _ReplyColumn(text: AppLocalizations.of(context).replyCoachOffline);
}
