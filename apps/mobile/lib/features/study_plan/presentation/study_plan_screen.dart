import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/data/today_plan.dart';
import 'package:study_coach/core/data/week_plan.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/plan_change_text.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/flashcards/data/flashcards_repository.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class StudyPlanScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<StudyPlanScreen> createState() => _StudyPlanScreenState();
}

class _StudyPlanScreenState extends ConsumerState<StudyPlanScreen> {
  /// The day picked on the week strip; 0 is today.
  int _dayIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final plan = ref.watch(todayPlanProvider(isArabic));
    final week = ref.watch(weekPlanProvider).value;
    final session = ref.watch(sessionProvider);
    final changeText = week == null ? null : _changeText(context, week);
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: Column(
        children: <Widget>[
          ScreenHeader(
            title: l10n.navPlanFull,
            trailing: RoundIconButton(
              icon: Icons.tune_rounded,
              onPressed: () => context.push('/settings/time'),
            ),
          ),
          Expanded(
            child: plan.when(
              loading: () => const LoadingView(),
              error: (_, _) => ErrorView(
                onRetry: () => ref
                  ..invalidate(weekPlanProvider)
                  ..invalidate(todayPlanProvider(isArabic)),
              ),
              data: (plans) {
                if (plans.isEmpty && (week?.days.isEmpty ?? true)) {
                  return EmptyState(
                    icon: Icons.calendar_month_rounded,
                    title: l10n.noPlanTitle,
                    body: l10n.noPlanBody,
                    action: AppButton(
                      label: l10n.addCourses,
                      icon: Icons.add_rounded,
                      isExpanded: false,
                      onPressed: () => context.push('/setup/courses'),
                    ),
                  );
                }
                final all = <(int, PlanItem)>[
                  for (final plan in plans)
                    for (final item in plan.items) (plan.course.id, item),
                ];
                final progress = TodayProgress.of(plans, session.doneTaskKeys);
                final total = progress.totalMinutes;
                final doneMinutes = progress.doneMinutes;
                final isAllDone = progress.isDone;
                final next = all
                    .where(
                      (row) => !session.doneTaskKeys.contains(
                        planTaskKey(row.$1, row.$2),
                      ),
                    )
                    .firstOrNull;
                final days = week?.days ?? const <PlanDay>[];
                final dayIndex = _dayIndex < days.length ? _dayIndex : 0;
                return ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 96),
                  children: <Widget>[
                    if (changeText != null) ...<Widget>[
                      InfoBanner(
                        title: l10n.planUpdatedTitle,
                        text: changeText,
                        icon: Icons.sync_rounded,
                      ),
                      const SizedBox(height: 16),
                    ],
                    _WeekStrip(
                      days: days,
                      selected: dayIndex,
                      onSelected: (index) => setState(() => _dayIndex = index),
                    ),
                    const _DueCardsCard(),
                    const SizedBox(height: 16),
                    if (dayIndex > 0)
                      _DayTasks(day: days[dayIndex])
                    else if (isAllDone)
                      _AllDoneCard(minutes: total, streak: session.streakDays)
                    else if (plans.isNotEmpty) ...<Widget>[
                      SectionTitle(
                        l10n.today,
                        trailing: Text(
                          l10n.minutesProgress(doneMinutes, total),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                      ThinBar(value: total == 0 ? 0 : doneMinutes / total),
                      const SizedBox(height: 12),
                      GlassCard(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: Column(
                          children: <Widget>[
                            for (final coursePlan in plans)
                              for (final item in coursePlan.items)
                                PlanTaskTile(
                                  courseId: coursePlan.course.id,
                                  item: item,
                                  title:
                                      coursePlan.topicNames[item.topicId] ?? '',
                                  subtitle:
                                      '${coursePlan.course.displayName(isArabic: isArabic)} · ${actionLabel(l10n, item.action)}',
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      AppButton(
                        label: l10n.startNextTask,
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => context.push(
                          next == null
                              ? '/quiz/start?course=${plans.first.course.id}'
                              : '/quiz/start?course=${next.$1}&topic=${next.$2.topicId}',
                        ),
                      ),
                    ] else
                      _DayTasks(day: days[0]),
                    SectionTitle(l10n.examCountdown),
                    const _ExamCountdown(),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String? _changeText(BuildContext context, WeekPlan week) {
    final change = week.change;
    if (change == null) {
      return null;
    }
    return planChangeTextFor(context, ref, change, today: week.today);
  }
}

/// The 7 days of the plan: each day's minutes, a dot when it has work and
/// a mark on exam days. Tapping a day shows its tasks.
class _WeekStrip extends StatelessWidget {
  const new({
    required this.days,
    required this.selected,
    required this.onSelected,
  });

  final List<PlanDay> days;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final textTheme = Theme.of(context).textTheme;
    final now = DateTime.now();
    return Row(
      children: <Widget>[
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final planDay = i < days.length ? days[i] : null;
                final day = planDay?.day ?? now.add(Duration(days: i));
                final isSelected = i == selected;
                final hasExam = planDay?.examCourseIds.isNotEmpty ?? false;
                final hasWork = planDay?.tasks.isNotEmpty ?? false;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: planDay == null ? null : () => onSelected(i),
                  child: Container(
                    margin: const EdgeInsetsDirectional.symmetric(
                      horizontal: 2,
                    ),
                    padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0x338B5CF6) : null,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : hasExam
                            ? AppColors.danger
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          intl.DateFormat.E(locale).format(day),
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                        ),
                        const SizedBox(height: 4),
                        Text('${day.day}', style: textTheme.titleMedium),
                        const SizedBox(height: 4),
                        if (hasExam)
                          const Icon(
                            Icons.event_rounded,
                            size: 12,
                            color: AppColors.danger,
                          )
                        else
                          CircleAvatar(
                            radius: 2.5,
                            backgroundColor: hasWork
                                ? AppColors.accent
                                : Colors.transparent,
                          ),
                        Text(
                          hasWork ? '${planDay!.minutes}' : '',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// A later day's tasks, read only: they are ticked off on their day.
class _DayTasks extends ConsumerWidget {
  const new({required this.day});

  final PlanDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    String courseName(int id) =>
        courses
            .where((course) => course.id == id)
            .firstOrNull
            ?.displayName(isArabic: isArabic) ??
        '';
    String topicName(int courseId, int topicId) =>
        (ref.watch(topicsProvider(courseId)).value ?? const <Topic>[])
            .where((topic) => topic.id == topicId)
            .firstOrNull
            ?.displayName(isArabic: isArabic) ??
        '';
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionTitle(
          intl.DateFormat.MMMEd(locale).format(day.day),
          trailing: Text(
            l10n.minutesShort(day.minutes),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
        for (final courseId in day.examCourseIds)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: InfoBanner(
              text: l10n.planExamDay(courseName(courseId)),
              icon: Icons.event_rounded,
              color: AppColors.danger,
            ),
          ),
        if (day.tasks.isEmpty)
          Text(
            l10n.planDayEmpty,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          )
        else
          GlassCard(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            child: Column(
              children: <Widget>[
                for (final task in day.tasks)
                  ListTile(
                    contentPadding: EdgeInsetsDirectional.zero,
                    leading: Icon(actionIcon(task.action), size: 20),
                    title: Text(
                      topicName(task.courseId, task.topicId),
                      style: textTheme.labelLarge,
                    ),
                    subtitle: Text(
                      '${courseName(task.courseId)} · '
                      '${task.isFollowUp ? l10n.planFollowUp : actionLabel(l10n, task.action)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    trailing: Text(
                      l10n.minutesShort(task.minutes),
                      style: textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AllDoneCard extends StatelessWidget {
  const new({required this.minutes, required this.streak});

  final int minutes;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: GlassCard(
        padding: const EdgeInsetsDirectional.all(24),
        child: Column(
          children: <Widget>[
            const Icon(Icons.check_rounded, size: 64, color: AppColors.success),
            const SizedBox(height: 12),
            Text(l10n.allDoneTitle, style: textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              l10n.allDoneBody(minutes, streak),
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamCountdown extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    final mine = courses
        .where((course) => session.selectedCourseIds.contains(course.id))
        .toList();
    final dated = mine
        .where((course) => session.examDates.containsKey(course.id))
        .toList();
    final undated = mine
        .where((course) => !session.examDates.containsKey(course.id))
        .toList();
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final course in dated.take(2)) ...<Widget>[
              Expanded(
                child: _CountdownCard(
                  course: course,
                  days: session.daysUntilExam(course.id) ?? 0,
                  name: course.displayName(isArabic: isArabic),
                ),
              ),
              if (course != dated.take(2).last) const SizedBox(width: 12),
            ],
          ],
        ),
        if (undated.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          GlassCard(
            onTap: () => context.push('/settings/exams'),
            child: Row(
              children: <Widget>[
                const Icon(Icons.event_busy_rounded, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.noExamDateFor(
                      undated
                          .map(
                            (course) => course.displayName(isArabic: isArabic),
                          )
                          .join('، '),
                    ),
                    style: textTheme.bodySmall,
                  ),
                ),
                Text(
                  l10n.add,
                  style: textTheme.labelLarge?.copyWith(
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CountdownCard extends ConsumerWidget {
  const new({required this.course, required this.days, required this.name});

  final Course course;
  final int days;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final readiness = ref.watch(readinessProvider(course.id)).value;
    final score = readiness?.score;
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      onTap: () => context.push('/courses/${course.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            name,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text('$days', style: textTheme.displayMedium),
          Text(
            l10n.days,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          ThinBar(value: score ?? 0, color: masteryColor(score), height: 5),
          const SizedBox(height: 6),
          Text(
            score == null ? l10n.noScoreYet : l10n.readinessPct(percent(score)),
            style: textTheme.bodySmall?.copyWith(
              color: score == null ? AppColors.warning : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Flashcards marked "review again" (or due again after "I know it") come
/// back here on their day. Hidden when nothing is due or the count can't load.
class _DueCardsCard extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final due = ref.watch(dueFlashcardsProvider).value ?? const <Flashcard>[];
    if (due.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 12),
      child: GlassCard(
        child: Row(
          children: <Widget>[
            const Icon(Icons.style_rounded, color: AppColors.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.dueCardsTitle(due.length),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            AppButton(
              label: l10n.dueCardsAction,
              isExpanded: false,
              onPressed: () => context.push('/flashcards/due'),
            ),
          ],
        ),
      ),
    );
  }
}
