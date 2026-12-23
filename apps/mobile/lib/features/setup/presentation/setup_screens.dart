import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/course_membership.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/notifications/reminder_widgets.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class _StepHeader extends StatelessWidget {
  const new({required this.title, required this.step, this.body});

  final String title;
  final int step;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ScreenHeader(
          title: title,
          trailing: Text(
            l10n.stepOf(step, 3),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ),
        if (text != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }
}

/// Step 1: pick courses.
class PickCoursesScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PickCoursesScreen> createState() => _PickCoursesScreenState();
}

class _PickCoursesScreenState extends ConsumerState<PickCoursesScreen> {
  String _query = '';
  bool _isCreating = false;

  Future<void> _addSubject() async {
    final l10n = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _NewSubjectDialog(),
    );
    if (name == null || name.trim().isEmpty || !mounted) {
      return;
    }
    setState(() => _isCreating = true);
    final id = await ref.read(courseMembershipProvider).createCourse(name);
    if (!mounted) {
      return;
    }
    setState(() => _isCreating = false);
    if (id == null) {
      showAppSnack(context, l10n.subjectCreateFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final courses = ref.watch(coursesProvider);
    final selected = ref.watch(sessionProvider).selectedCourseIds;
    final isArabic = isArabicContext(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          _StepHeader(
            title: l10n.pickCourses,
            step: 1,
            body: l10n.pickCoursesBody,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: l10n.searchCourses,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: l10n.addSubject,
                    kind: AppButtonKind.ghost,
                    icon: Icons.add_rounded,
                    isLoading: _isCreating,
                    onPressed: _addSubject,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: l10n.joinWithCode,
                    kind: AppButtonKind.ghost,
                    icon: Icons.vpn_key_rounded,
                    onPressed: () => context.push('/join'),
                  ),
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
                final visible = rows.where((course) {
                  final query = _query.trim().toLowerCase();
                  return query.isEmpty ||
                      course.name.toLowerCase().contains(query) ||
                      (course.nameAr ?? '').contains(query) ||
                      course.code.toLowerCase().contains(query);
                }).toList();
                return ListView.separated(
                  padding: const EdgeInsetsDirectional.all(20),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final course = visible[index];
                    final isOn = selected.contains(course.id);
                    return GlassCard(
                      borderColor: isOn ? AppColors.primary : null,
                      color: isOn ? const Color(0x1F8B5CF6) : null,
                      onTap: () => ref
                          .read(sessionProvider.notifier)
                          .toggleCourse(course.id),
                      child: Row(
                        children: <Widget>[
                          IconTile(icon: courseIcon(course.id)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  course.displayName(isArabic: isArabic),
                                  style: textTheme.titleMedium,
                                ),
                                Text(
                                  '${course.name} · ${course.code}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            isOn
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            color: isOn
                                ? AppColors.success
                                : AppColors.textMuted,
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: AppButton(
              label: l10n.continueWithCourses(selected.length),
              onPressed: selected.isEmpty
                  ? null
                  : () {
                      // Join on the server in the background; the next
                      // screens don't need the result.
                      unawaited(
                        ref.read(courseMembershipProvider).joinSelected(),
                      );
                      unawaited(context.push('/setup/exams'));
                    },
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 2: exam dates per course (optional).
class ExamDatesScreen extends ConsumerWidget {
  const new({this.isSetup = true, super.key});

  final bool isSetup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final isArabic = isArabicContext(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final textTheme = Theme.of(context).textTheme;
    final mine = courses
        .where((course) => session.selectedCourseIds.contains(course.id))
        .toList();

    Future<void> pick(Course course) async {
      final now = DateTime.now();
      final date = await showDatePicker(
        context: context,
        initialDate:
            session.examDates[course.id] ?? now.add(const Duration(days: 14)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 365)),
      );
      if (date != null) {
        final isSaved = await ref
            .read(profileSyncProvider)
            .setExamDate(course.id, date);
        if (!isSaved && context.mounted) {
          showAppSnack(context, AppLocalizations.of(context).saveFailed);
        }
      }
    }

    return AppScaffold(
      body: Column(
        children: <Widget>[
          if (isSetup)
            _StepHeader(
              title: l10n.examDates,
              step: 2,
              body: l10n.examDatesBody,
            )
          else
            ScreenHeader(title: l10n.examDates),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.all(20),
              children: <Widget>[
                GlassCard(
                  padding: EdgeInsetsDirectional.zero,
                  child: Column(
                    children: <Widget>[
                      for (final course in mine)
                        ListTile(
                          contentPadding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          title: Text(
                            course.displayName(isArabic: isArabic),
                            style: textTheme.titleMedium,
                          ),
                          subtitle: Text(
                            session.examDates[course.id] == null
                                ? l10n.noDateYet
                                : l10n.finalExam,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          trailing: AppChip(
                            icon: session.examDates[course.id] == null
                                ? Icons.add_rounded
                                : Icons.event_rounded,
                            label: switch (session.examDates[course.id]) {
                              final date? => intl.DateFormat.yMMMd(
                                locale,
                              ).format(date),
                              null => l10n.addDate,
                            },
                            onTap: () => pick(course),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: Column(
              children: <Widget>[
                AppButton(
                  label: isSetup ? l10n.continueLabel : l10n.save,
                  onPressed: () =>
                      isSetup ? context.push('/setup/time') : context.pop(),
                ),
                if (isSetup)
                  AppButton(
                    label: l10n.skipAddLater,
                    kind: AppButtonKind.text,
                    onPressed: () => context.push('/setup/time'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 3: minutes per day.
class DailyTimeScreen extends ConsumerWidget {
  const new({this.isSetup = true, super.key});

  final bool isSetup;

  /// Setup promises a daily reminder, so finishing it asks the phone for
  /// permission and turns the reminder on.
  Future<void> _finishSetup(BuildContext context, WidgetRef ref) async {
    await switchDailyReminder(context, ref, isOn: true);
    if (context.mounted) {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final minutes = ref.watch(sessionProvider).dailyMinutes;
    final textTheme = Theme.of(context).textTheme;
    const options = <int>[30, 60, 90, 120];
    return AppScaffold(
      body: Column(
        children: <Widget>[
          if (isSetup)
            _StepHeader(
              title: l10n.dailyTime,
              step: 3,
              body: l10n.dailyTimeBody,
            )
          else
            ScreenHeader(title: l10n.dailyTime),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.all(20),
              children: <Widget>[
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.45,
                  children: <Widget>[
                    for (final option in options)
                      GlassCard(
                        borderColor: option == minutes
                            ? AppColors.primary
                            : null,
                        color: option == minutes
                            ? const Color(0x268B5CF6)
                            : null,
                        onTap: () async {
                          final isSaved = await ref
                              .read(profileSyncProvider)
                              .setDailyMinutes(option);
                          if (!isSaved && context.mounted) {
                            showAppSnack(
                              context,
                              AppLocalizations.of(context).saveFailed,
                            );
                          }
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text('$option', style: textTheme.displayMedium),
                            Text(
                              option == 60
                                  ? l10n.minutesSuggested
                                  : l10n.minutes,
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                ReminderControls(isSetup: isSetup),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: AppButton(
              label: isSetup ? l10n.startStudying : l10n.save,
              onPressed: () =>
                  isSetup ? _finishSetup(context, ref) : context.pop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewSubjectDialog extends StatefulWidget {
  const new();

  @override
  State<_NewSubjectDialog> createState() => _NewSubjectDialogState();
}

class _NewSubjectDialogState extends State<_NewSubjectDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text(l10n.addSubject),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 120,
        decoration: InputDecoration(
          labelText: l10n.newSubjectName,
          hintText: l10n.newSubjectHint,
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l10n.createSubject),
        ),
      ],
    );
  }
}
