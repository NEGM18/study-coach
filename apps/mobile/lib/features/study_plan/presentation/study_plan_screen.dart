import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Today's tasks for one course, as the plan screen shows them.
class _CoursePlan {
  const new(this.course, this.items, this.topicNames);

  final Course course;
  final List<PlanItem> items;
  final Map<int, String> topicNames;
}

/// Plan tasks for every selected course, top items first, capped at the
/// student's daily minutes.
final FutureProviderFamily<List<_CoursePlan>, bool> _todayPlanProvider =
    FutureProvider.family<List<_CoursePlan>, bool>((ref, isArabic) async {
      final session = ref.watch(sessionProvider);
      final courses = await ref.watch(coursesProvider.future);
      final mine =
          courses
              .where((course) => session.selectedCourseIds.contains(course.id))
              .toList()
            ..sort(
              (a, b) => (session.daysUntilExam(a.id) ?? 999).compareTo(
                session.daysUntilExam(b.id) ?? 999,
              ),
            );
      final plans = <_CoursePlan>[];
      var budget = session.dailyMinutes;
      for (final course in mine.take(2)) {
        final items = await ref.watch(studyPlanProvider(course.id).future);
        final topics = await ref.watch(topicsProvider(course.id).future);
        final picked = <PlanItem>[];
        for (final item in items) {
          if (budget - item.minutes < 0 || picked.length >= 3) {
            break;
          }
          budget -= item.minutes;
          picked.add(item);
        }
        if (picked.isNotEmpty) {
          plans.add(
            _CoursePlan(course, picked, <int, String>{
              for (final topic in topics)
                topic.id: topic.displayName(isArabic: isArabic),
            }),
          );
        }
      }
      return plans;
    });

class StudyPlanScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final plan = ref.watch(_todayPlanProvider(isArabic));
    final session = ref.watch(sessionProvider);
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
                onRetry: () => ref.invalidate(_todayPlanProvider(isArabic)),
              ),
              data: (plans) {
                if (plans.isEmpty) {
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
                final total = all.fold<int>(
                  0,
                  (sum, row) => sum + row.$2.minutes,
                );
                final doneMinutes = all
                    .where(
                      (row) => session.doneTaskKeys.contains(
                        planTaskKey(row.$1, row.$2),
                      ),
                    )
                    .fold<int>(0, (sum, row) => sum + row.$2.minutes);
                final isAllDone = doneMinutes == total && total > 0;
                return ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 96),
                  children: <Widget>[
                    InfoBanner(
                      title: l10n.planUpdatedTitle,
                      text: l10n.planUpdatedBody,
                      icon: Icons.sync_rounded,
                    ),
                    const SizedBox(height: 16),
                    const _WeekStrip(),
                    if (isAllDone)
                      _AllDoneCard(minutes: total, streak: session.streakDays)
                    else ...<Widget>[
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
                          '/quiz/start?course=${plans.first.course.id}',
                        ),
                      ),
                    ],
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
}

class _WeekStrip extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = DateTime.now();
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: <Widget>[
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = now.add(Duration(days: i));
                final isToday = i == 0;
                return Container(
                  margin: const EdgeInsetsDirectional.symmetric(horizontal: 2),
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isToday ? const Color(0x338B5CF6) : null,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: isToday ? AppColors.primary : Colors.transparent,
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
                      CircleAvatar(
                        radius: 2.5,
                        backgroundColor: i < 5
                            ? AppColors.accent
                            : Colors.transparent,
                      ),
                    ],
                  ),
                );
              },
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
