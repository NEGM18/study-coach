import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/invites/presentation/invite_sheet.dart';
import 'package:study_coach/features/quiz/presentation/unfinished_quizzes.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class CoursesScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final courses = ref.watch(coursesProvider);
    final selected = ref.watch(sessionProvider).selectedCourseIds;
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: Column(
        children: <Widget>[
          ScreenHeader(
            title: l10n.navCourses,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                RoundIconButton(
                  icon: Icons.vpn_key_rounded,
                  tooltip: l10n.joinWithCode,
                  onPressed: () => context.push('/join'),
                ),
                const SizedBox(width: 8),
                RoundIconButton(
                  icon: Icons.add_rounded,
                  tooltip: l10n.addCourses,
                  onPressed: () => context.push('/setup/courses'),
                ),
              ],
            ),
          ),
          Expanded(
            child: courses.when(
              loading: () => const LoadingView(),
              error: (_, _) =>
                  ErrorView(onRetry: () => ref.invalidate(coursesProvider)),
              data: (rows) {
                final mine = rows
                    .where((course) => selected.contains(course.id))
                    .toList();
                if (mine.isEmpty) {
                  return EmptyState(
                    icon: Icons.menu_book_rounded,
                    title: l10n.noCoursesTitle,
                    body: l10n.noCoursesBody,
                    action: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AppButton(
                          label: l10n.addCourses,
                          icon: Icons.add_rounded,
                          isExpanded: false,
                          onPressed: () => context.push('/setup/courses'),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          label: l10n.joinWithCode,
                          icon: Icons.vpn_key_rounded,
                          kind: AppButtonKind.ghost,
                          isExpanded: false,
                          onPressed: () => context.push('/join'),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 96),
                  itemCount: mine.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) =>
                      _CourseCard(course: mine[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseCard extends ConsumerWidget {
  const new({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final readiness = ref.watch(readinessProvider(course.id)).value;
    final lectures = ref.watch(lecturesProvider(course.id)).value;
    final days = ref.watch(sessionProvider).daysUntilExam(course.id);
    final score = readiness?.score;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.textSecondary);
    return GlassCard(
      onTap: () => context.push('/courses/${course.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconTile(icon: courseIcon(course.id)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      course.displayName(isArabic: isArabicContext(context)),
                      style: textTheme.titleMedium,
                    ),
                    Text(course.name, style: muted),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_left_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              const Icon(
                Icons.description_outlined,
                size: 15,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(l10n.lecturesCount(lectures?.length ?? 0), style: muted),
              const SizedBox(width: 14),
              const Icon(
                Icons.event_rounded,
                size: 15,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                days == null ? l10n.noDateYet : l10n.examInDays(days),
                style: muted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Text(
                score == null
                    ? l10n.noScoreYet
                    : l10n.readinessPct(percent(score)),
                style: textTheme.bodySmall?.copyWith(
                  color: score == null ? AppColors.warning : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ThinBar(
                  value: score ?? 0,
                  color: masteryColor(score),
                  height: 5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Course detail with Lectures / Topics / Quizzes / Exam tabs.
class CourseDetailScreen extends ConsumerWidget {
  const new({required this.courseId, super.key});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final course = ref.watch(courseProvider(courseId)).value;
    final readiness = ref.watch(readinessProvider(courseId)).value;
    final days = ref.watch(sessionProvider).daysUntilExam(courseId);
    final score = readiness?.score;
    final textTheme = Theme.of(context).textTheme;
    return DefaultTabController(
      length: 4,
      child: AppScaffold(
        floatingActionButton: const AskCoachButton(),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ScreenHeader(
              title:
                  course?.displayName(isArabic: isArabicContext(context)) ?? '',
              trailing: course == null
                  ? null
                  : RoundIconButton(
                      key: const ValueKey<String>('invite-classmates'),
                      icon: Icons.person_add_alt_1_rounded,
                      tooltip: l10n.inviteClassmates,
                      onPressed: () => showInviteSheet(context, course),
                    ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
              child: Row(
                children: <Widget>[
                  IconTile(icon: courseIcon(courseId), size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${course?.name ?? ''} · ${course?.code ?? ''}',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          <String>[
                            if (days != null) l10n.examInDays(days),
                            if (score == null)
                              l10n.noScoreYet
                            else
                              l10n.readinessPct(percent(score)),
                          ].join(' · '),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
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
                tabs: <Widget>[
                  Tab(text: l10n.tabLectures, height: 38),
                  Tab(text: l10n.tabTopics, height: 38),
                  Tab(text: l10n.tabQuizzes, height: 38),
                  Tab(text: l10n.tabExam, height: 38),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  _LecturesTab(courseId: courseId),
                  _TopicsTab(courseId: courseId),
                  _QuizzesTab(courseId: courseId),
                  _ExamTab(courseId: courseId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LecturesTab extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lectures = ref.watch(lecturesProvider(courseId));
    final locale = Localizations.localeOf(context).toLanguageTag();
    final textTheme = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(lecturesProvider(courseId).future),
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
        children: <Widget>[
          AppButton(
            label: l10n.uploadNewLecture,
            kind: AppButtonKind.ghost,
            icon: Icons.upload_rounded,
            onPressed: () => context.push('/upload?course=$courseId'),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: l10n.recordInApp,
            kind: AppButtonKind.ghost,
            icon: Icons.fiber_manual_record_rounded,
            onPressed: () => context.push('/record?course=$courseId'),
          ),
          const SizedBox(height: 12),
          ...lectures.when(
            loading: () => <Widget>[const LoadingView()],
            error: (_, _) => <Widget>[
              ErrorView(
                onRetry: () => ref.invalidate(lecturesProvider(courseId)),
              ),
            ],
            data: (rows) => rows.isEmpty
                ? <Widget>[
                    EmptyState(
                      icon: Icons.description_outlined,
                      title: l10n.noLecturesTitle,
                      body: l10n.noLecturesBody,
                    ),
                  ]
                : <Widget>[
                    for (final lecture in rows)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 10),
                        child: GlassCard(
                          onTap: () => context.push('/lectures/${lecture.id}'),
                          child: Row(
                            children: <Widget>[
                              IconTile(icon: sourceIcon(lecture.sourceType)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      lecture.displayTitle(
                                        isArabic: isArabicContext(context),
                                      ),
                                      style: textTheme.titleMedium,
                                    ),
                                    Text(
                                      <String>[
                                        intl.DateFormat.MMMd(locale)
                                            .format(lecture.createdAt),
                                        if (lecture.isSharedByClassmate)
                                          l10n.sharedWithClass,
                                      ].join(' · '),
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              LectureStatusPill(status: lecture.status),
                            ],
                          ),
                        ),
                      ),
                  ],
          ),
        ],
      ),
    );
  }
}

class _TopicsTab extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final topics = ref.watch(topicProgressProvider(courseId));
    return topics.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorView(
        onRetry: () => ref.invalidate(topicProgressProvider(courseId)),
      ),
      data: (rows) => ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
        children: <Widget>[
          Text(
            l10n.topicsHint,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          GlassCard(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
            child: Column(
              children: <Widget>[
                for (final row in rows)
                  MasteryRow(
                    name: row.topic.displayName(
                      isArabic: isArabicContext(context),
                    ),
                    mastery: row.mastery,
                    onTap: () => context.push(
                      '/quiz/start?course=$courseId&topic=${row.topic.id}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizzesTab extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref
        .watch(sessionProvider)
        .quizHistory
        .where((quiz) => quiz.courseId == courseId)
        .toList();
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
      children: <Widget>[
        AppButton(
          label: l10n.newQuiz,
          icon: Icons.add_rounded,
          onPressed: () => context.push('/quiz/start?course=$courseId'),
        ),
        const SizedBox(height: 12),
        if (history.isEmpty)
          EmptyState(
            icon: Icons.checklist_rounded,
            title: l10n.noQuizzesTitle,
            body: l10n.noQuizzesBody,
          )
        else
          QuizHistoryList(records: history),
      ],
    );
  }
}

/// All quizzes across courses.
class QuizzesScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.navQuizzes),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 96),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${session.quizHistory.length}',
                              style: textTheme.headlineMedium,
                            ),
                            Text(l10n.quizzesTaken, style: textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              percent(session.quizAccuracy),
                              style: textTheme.headlineMedium,
                            ),
                            Text(l10n.average, style: textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const UnfinishedQuizzes(),
                QuizHistoryList(records: session.quizHistory),
                const SizedBox(height: 16),
                AppButton(
                  label: l10n.newQuiz,
                  icon: Icons.add_rounded,
                  onPressed: () => context.push(
                    '/quiz/start?course=${session.focusCourseId}',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Past quizzes with their scores.
class QuizHistoryList extends StatelessWidget {
  const new({required this.records, super.key});

  final List<QuizRecord> records;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
      child: Column(
        children: <Widget>[
          for (final record in records)
            ListTile(
              leading: const IconTile(icon: Icons.checklist_rounded, size: 34),
              title: Text(record.title, style: textTheme.labelLarge),
              subtitle: Text(
                intl.DateFormat.MMMd(locale).format(record.finishedAt),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              trailing: Text(
                '${record.correct}/${record.total}',
                style: textTheme.titleMedium?.copyWith(
                  color: masteryColor(record.correct / record.total),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExamTab extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final readiness = ref.watch(readinessProvider(courseId)).value;
    final date = session.examDates[courseId];
    final days = session.daysUntilExam(courseId);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 96),
      children: <Widget>[
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(l10n.finalExam, style: textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          date == null
                              ? l10n.noDateYet
                              : intl.DateFormat.yMMMMEEEEd(locale).format(date),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (days != null)
                          Text(
                            l10n.inDays(days),
                            style: textTheme.headlineMedium,
                          ),
                      ],
                    ),
                  ),
                  ProgressRing(value: readiness?.score, size: 92),
                ],
              ),
              const SizedBox(height: 14),
              AppButton(
                label: date == null ? l10n.addDate : l10n.changeDate,
                kind: AppButtonKind.ghost,
                isSmall: true,
                icon: Icons.event_rounded,
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date ?? now.add(const Duration(days: 14)),
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 365)),
                  );
                  if (picked == null) {
                    return;
                  }
                  final isSaved = await ref
                      .read(profileSyncProvider)
                      .setExamDate(courseId, picked);
                  if (!isSaved && context.mounted) {
                    showAppSnack(context, l10n.saveFailed);
                  }
                },
              ),
              if (date != null)
                AppButton(
                  label: l10n.removeDate,
                  kind: AppButtonKind.text,
                  isSmall: true,
                  icon: Icons.event_busy_rounded,
                  onPressed: () async {
                    final isSaved = await ref
                        .read(profileSyncProvider)
                        .clearExamDate(courseId);
                    if (!isSaved && context.mounted) {
                      showAppSnack(context, l10n.saveFailed);
                    }
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: l10n.fullCourseQuiz,
          icon: Icons.play_arrow_rounded,
          onPressed: () => context.push(
            QuizRequest(
              scope: QuizScope.course,
              courseId: courseId,
              count: courseQuizCount,
            ).location,
          ),
        ),
      ],
    );
  }
}
