import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/data/student_school.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/l10n/language_toggle.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/notifications/reminder_widgets.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/features/profile/data/account_repository.dart';
import 'package:study_coach/features/usage/presentation/usage_card.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Profile & settings.
class ProfileScreen extends ConsumerWidget {
  const new({super.key});

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteAccountDialog(),
    );
    if (!(isConfirmed ?? false) || !context.mounted) {
      return;
    }
    final isDeleted = await ref.read(accountRepositoryProvider).deleteAccount();
    if (!context.mounted) {
      return;
    }
    if (isDeleted) {
      context.go('/welcome');
    } else {
      showAppSnack(context, l10n.deleteAccountFailed);
    }
  }

  Future<void> _editName(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (context) =>
          _NameDialog(initial: ref.read(sessionProvider).userName),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) {
      return;
    }
    final isSaved = await ref.read(profileSyncProvider).setDisplayName(name);
    if (!isSaved && context.mounted) {
      showAppSnack(context, l10n.saveFailed);
    }
  }

  Future<void> _editSchool(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final school = await showDialog<StudentSchool>(
      context: context,
      builder: (context) =>
          _SchoolDialog(initial: ref.read(studentSchoolProvider)),
    );
    if (school == null || !context.mounted) {
      return;
    }
    final isSaved = await ref
        .read(profileSyncProvider)
        .setSchool(university: school.university, faculty: school.faculty);
    if (!isSaved && context.mounted) {
      showAppSnack(context, l10n.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final school = ref.watch(studentSchoolProvider);
    final reminders =
        ref.watch(reminderSettingsProvider).value ?? ReminderSettings.defaults;
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final textTheme = Theme.of(context).textTheme;
    final isArabic = isArabicContext(context);
    final myCourses = courses
        .where((course) => session.selectedCourseIds.contains(course.id))
        .map((course) => course.displayName(isArabic: isArabic))
        .join(isArabic ? '، ' : ', ');
    final prefs = <String, String>{
      'lectureReady': l10n.prefLectureReady,
      'planUpdated': l10n.prefPlanUpdated,
      'examSoon': l10n.prefExamSoon,
      'dailyReminder': l10n.prefDailyReminder,
    };
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.navProfile),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
              children: <Widget>[
                GlassCard(
                  onTap: () => _editName(context, ref),
                  child: Row(
                    children: <Widget>[
                      UserAvatar(initial: session.initial, size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(session.userName, style: textTheme.titleLarge),
                            Text(
                              session.email,
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (!school.isEmpty)
                              Text(
                                school.label,
                                key: const ValueKey<String>('profile-school'),
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.editName,
                        icon: const Icon(Icons.edit_outlined),
                        color: AppColors.textSecondary,
                        onPressed: () => _editName(context, ref),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _Stat(
                        value: '${session.streakDays}',
                        label: l10n.dayStreak,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Stat(
                        value: '${session.quizCount}',
                        label: l10n.quizzesTaken,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Stat(
                        value: percent(session.quizAccuracy),
                        label: l10n.correctAnswers,
                      ),
                    ),
                  ],
                ),
                const UsageCard(),
                SectionTitle(l10n.studySettings),
                GlassCard(
                  padding: EdgeInsetsDirectional.zero,
                  child: Column(
                    children: <Widget>[
                      _SettingTile(
                        icon: Icons.school_rounded,
                        title: l10n.schoolTitle,
                        value: school.isEmpty ? l10n.schoolAdd : school.label,
                        onTap: () => _editSchool(context, ref),
                      ),
                      _SettingTile(
                        icon: Icons.schedule_rounded,
                        title: l10n.dailyTime,
                        value: '${session.dailyMinutes} ${l10n.minutes}',
                        onTap: () => context.push('/settings/time'),
                      ),
                      _SettingTile(
                        icon: Icons.event_rounded,
                        title: l10n.examDates,
                        value: '${session.examDates.length}',
                        onTap: () => context.push('/settings/exams'),
                      ),
                      _SettingTile(
                        icon: Icons.menu_book_rounded,
                        title: l10n.navCourses,
                        value: myCourses,
                        onTap: () => context.push('/courses'),
                      ),
                    ],
                  ),
                ),
                SectionTitle(l10n.language),
                const LanguageToggle(),
                SectionTitle(l10n.notifications),
                GlassCard(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                  child: Column(
                    children: <Widget>[
                      for (final entry in prefs.entries)
                        SwitchListTile(
                          value: switch (entry.key) {
                            // Phone reminders: saved on the phone and
                            // only on once notifications are allowed.
                            'dailyReminder' =>
                              reminders.isDailyOn && reminders.isAllowed,
                            'examSoon' =>
                              reminders.isExamOn && reminders.isAllowed,
                            'lectureReady' => reminders.showsLectureAlerts,
                            _ => reminders.showsPlanAlerts,
                          },
                          title: Text(entry.value, style: textTheme.labelLarge),
                          onChanged: (isOn) => switch (entry.key) {
                            'dailyReminder' => switchDailyReminder(
                              context,
                              ref,
                              isOn: isOn,
                            ),
                            'examSoon' => switchExamReminder(
                              context,
                              ref,
                              isOn: isOn,
                            ),
                            'lectureReady' => switchLectureReadyAlerts(
                              context,
                              ref,
                              isOn: isOn,
                            ),
                            _ => switchPlanUpdatedAlerts(
                              context,
                              ref,
                              isOn: isOn,
                            ),
                          },
                        ),
                    ],
                  ),
                ),
                SectionTitle(l10n.about),
                GlassCard(
                  padding: EdgeInsetsDirectional.zero,
                  child: Column(
                    children: <Widget>[
                      _SettingTile(
                        icon: Icons.help_outline_rounded,
                        title: l10n.helpTitle,
                        value: '',
                        onTap: () => context.push('/help'),
                      ),
                      _SettingTile(
                        icon: Icons.privacy_tip_outlined,
                        title: l10n.privacyTitle,
                        value: '',
                        onTap: () => context.push('/privacy'),
                      ),
                      _SettingTile(
                        icon: Icons.info_outline_rounded,
                        title: l10n.appTitle,
                        value: l10n.version('0.3.0'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                AppButton(
                  label: l10n.logout,
                  kind: AppButtonKind.ghost,
                  icon: Icons.logout_rounded,
                  onPressed: () async {
                    await ref.read(authControllerProvider).signOut();
                    if (context.mounted) {
                      context.go('/welcome');
                    }
                  },
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.deleteAccount,
                  kind: AppButtonKind.text,
                  onPressed: () => _confirmDelete(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const new({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsetsDirectional.symmetric(
        vertical: 14,
        horizontal: 8,
      ),
      child: Column(
        children: <Widget>[
          Text(value, style: textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.accent),
      title: Text(title, style: textTheme.labelLarge),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 160),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const new({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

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
      title: Text(l10n.editName),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: l10n.yourName),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Asks the student to type the confirm word ("امسح" in Arabic) before the
/// delete button works, so an account is never deleted by one stray tap.
class DeleteAccountDialog extends StatefulWidget {
  const new({super.key});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final TextEditingController _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final word = l10n.deleteAccountConfirmWord;
    return AlertDialog(
      title: Text(l10n.deleteAccountTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.deleteAccountBody),
          const SizedBox(height: 16),
          Text(l10n.deleteAccountTypeToConfirm(word)),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey<String>('delete-account-confirm'),
            controller: _typed,
            autofocus: true,
            decoration: InputDecoration(hintText: word),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _typed.text.trim() == word
              ? () => Navigator.of(context).pop(true)
              : null,
          child: Text(
            l10n.deleteAccount,
            style: TextStyle(
              color: _typed.text.trim() == word
                  ? AppColors.danger
                  : AppColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _SchoolDialog extends StatefulWidget {
  const new({required this.initial});

  final StudentSchool initial;

  @override
  State<_SchoolDialog> createState() => _SchoolDialogState();
}

class _SchoolDialogState extends State<_SchoolDialog> {
  late final _university = TextEditingController(
    text: widget.initial.university,
  );
  late final _faculty = TextEditingController(text: widget.initial.faculty);

  @override
  void dispose() {
    _university.dispose();
    _faculty.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context)
      .pop(StudentSchool(university: _university.text, faculty: _faculty.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text(l10n.schoolTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            key: const ValueKey<String>('school-university'),
            controller: _university,
            autofocus: true,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: l10n.schoolUniversity),
          ),
          TextField(
            key: const ValueKey<String>('school-faculty'),
            controller: _faculty,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l10n.schoolFaculty),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}
