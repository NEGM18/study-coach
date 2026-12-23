import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Progress & readiness per course. A course with no assessed topic shows
/// "No score yet" instead of 0%.
class ProgressScreen extends ConsumerStatefulWidget {
  const new({this.initialCourseId, super.key});

  final int? initialCourseId;

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  int? _courseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final courses = (ref.watch(coursesProvider).value ?? const <Course>[])
        .where((course) => session.selectedCourseIds.contains(course.id))
        .toList();
    final courseId =
        _courseId ?? widget.initialCourseId ?? session.focusCourseId;
    final isArabic = isArabicContext(context);
    return AppScaffold(
      floatingActionButton: const AskCoachButton(),
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.navProgressFull),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
              itemCount: courses.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => Center(
                child: AppChip(
                  label: courses[index].displayName(isArabic: isArabic),
                  isSelected: courses[index].id == courseId,
                  onTap: () => setState(() => _courseId = courses[index].id),
                ),
              ),
            ),
          ),
          Expanded(child: _CourseProgress(courseId: courseId)),
        ],
      ),
    );
  }
}

class _CourseProgress extends ConsumerWidget {
  const new({required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final readiness = ref.watch(readinessProvider(courseId));
    final topics = ref.watch(topicProgressProvider(courseId));
    final session = ref.watch(sessionProvider);
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    final value = readiness.value;
    if (readiness.hasError) {
      return ErrorView(
        onRetry: () => ref.invalidate(readinessProvider(courseId)),
      );
    }
    if (value == null) {
      return const LoadingView();
    }
    final score = value.score;
    final days = session.daysUntilExam(courseId);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 96),
      children: <Widget>[
        GlassCard(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            children: <Widget>[
              ProgressRing(
                value: score,
                size: 170,
                stroke: 14,
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      score == null ? '—' : percent(score),
                      style: textTheme.displayMedium,
                    ),
                    Text(
                      score == null ? l10n.noScoreYet : l10n.examReadiness,
                      style: textTheme.bodySmall?.copyWith(
                        color: score == null
                            ? AppColors.warning
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (score == null) ...<Widget>[
                Text(l10n.needToSeeYouFirst, style: textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  l10n.noScoreBody,
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: l10n.placementQuiz,
                  icon: Icons.checklist_rounded,
                  onPressed: () =>
                      context.push(placementQuizLocation(courseId)),
                ),
              ] else ...<Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    if (days != null)
                      StatusPill(
                        label: l10n.examInDays(days),
                        color: AppColors.accent,
                        icon: Icons.event_rounded,
                      ),
                    StatusPill(
                      label: l10n.basedOnTopics(
                        value.assessedTopicCount,
                        value.topicCount,
                      ),
                      color: AppColors.info,
                      icon: Icons.track_changes_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.readinessExplain,
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: _StatTile(
                icon: Icons.checklist_rounded,
                value: '${session.quizHistory.length}',
                label: l10n.quizzesTaken,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                icon: Icons.track_changes_rounded,
                value: percent(session.quizAccuracy),
                label: l10n.correctAnswers,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                icon: Icons.local_fire_department_rounded,
                value: '${session.streakDays}',
                label: l10n.dayStreak,
              ),
            ),
          ],
        ),
        SectionTitle(
          l10n.studyTimeThisWeek,
          trailing: Text(
            l10n.hoursMinutes(
              session.weeklyMinutes.fold<int>(0, (a, b) => a + b),
            ),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
        _WeekChart(minutes: session.weeklyMinutes),
        SectionTitle(l10n.topicsWeakToStrong),
        topics.when(
          loading: () => const LoadingView(),
          error: (_, _) => const SizedBox.shrink(),
          data: (rows) => GlassCard(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
            child: Column(
              children: <Widget>[
                for (final row in rows)
                  MasteryRow(
                    name: row.topic.displayName(isArabic: isArabic),
                    mastery: row.mastery,
                    onTap: () => context.push(
                      '/quiz/start?course=$courseId&topic=${row.topic.id}',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const new({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsetsDirectional.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.accent),
          const SizedBox(height: 6),
          Text(value, style: textTheme.headlineSmall),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  const new({required this.minutes});

  final List<int> minutes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final peak = minutes.fold<int>(1, (a, b) => a > b ? a : b);
    return GlassCard(
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                for (final value in minutes)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          '$value',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: value / peak),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, factor, _) => Container(
                            width: 26,
                            height: 90 * factor,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Color(0xFFA78BFA),
                                  AppColors.primaryStrong,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.weeklyGoalNote(60),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
