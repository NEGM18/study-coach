import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/notifications/reminder_sync.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Turns the daily reminder on or off; tells the student when the phone
/// refused notifications.
Future<void> switchDailyReminder(
  BuildContext context,
  WidgetRef ref, {
  required bool isOn,
}) async {
  final isDone = await ref
      .read(reminderSettingsProvider.notifier)
      .setDailyOn(isOn: isOn);
  if (!isDone && context.mounted) {
    showAppSnack(context, AppLocalizations.of(context).remindersBlocked);
  }
}

/// Turns the exam reminders on or off, like [switchDailyReminder].
Future<void> switchExamReminder(
  BuildContext context,
  WidgetRef ref, {
  required bool isOn,
}) async {
  final isDone = await ref
      .read(reminderSettingsProvider.notifier)
      .setExamOn(isOn: isOn);
  if (!isDone && context.mounted) {
    showAppSnack(context, AppLocalizations.of(context).remindersBlocked);
  }
}

/// Turns "lecture ready" phone alerts on or off, like [switchDailyReminder].
Future<void> switchLectureReadyAlerts(
  BuildContext context,
  WidgetRef ref, {
  required bool isOn,
}) async {
  final isDone = await ref
      .read(reminderSettingsProvider.notifier)
      .setLectureReadyOn(isOn: isOn);
  if (!isDone && context.mounted) {
    showAppSnack(context, AppLocalizations.of(context).remindersBlocked);
  }
}

/// Turns "plan updated" phone alerts on or off, like [switchDailyReminder].
Future<void> switchPlanUpdatedAlerts(
  BuildContext context,
  WidgetRef ref, {
  required bool isOn,
}) async {
  final isDone = await ref
      .read(reminderSettingsProvider.notifier)
      .setPlanUpdatedOn(isOn: isOn);
  if (!isDone && context.mounted) {
    showAppSnack(context, AppLocalizations.of(context).remindersBlocked);
  }
}

/// Opens the time picker and saves the new reminder time.
Future<void> pickReminderTime(BuildContext context, WidgetRef ref) async {
  final settings =
      ref.read(reminderSettingsProvider).value ?? ReminderSettings.defaults;
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: settings.hour, minute: settings.minute),
  );
  if (picked != null) {
    await ref
        .read(reminderSettingsProvider.notifier)
        .setTime(hour: picked.hour, minute: picked.minute);
  }
}

/// Daily reminder switch, reminder time and a line saying when it comes.
/// In [isSetup] mode the switch is hidden: finishing setup turns the
/// reminder on (see the setup daily time screen).
class ReminderControls extends ConsumerWidget {
  const new({this.isSetup = false, super.key});

  final bool isSetup;

  static const Key switchKey = Key('reminder-daily-switch');
  static const Key timeKey = Key('reminder-time-tile');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final settings =
        ref.watch(reminderSettingsProvider).value ?? ReminderSettings.defaults;
    final isOn = isSetup || (settings.isDailyOn && settings.isAllowed);
    final time = formatReminderTime(context, settings);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GlassCard(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Column(
            children: <Widget>[
              if (!isSetup)
                SwitchListTile(
                  key: switchKey,
                  value: isOn,
                  title: Text(
                    l10n.prefDailyReminder,
                    style: textTheme.labelLarge,
                  ),
                  onChanged: (value) =>
                      switchDailyReminder(context, ref, isOn: value),
                ),
              ListTile(
                key: timeKey,
                enabled: isOn,
                leading: const Icon(
                  Icons.alarm_rounded,
                  color: AppColors.accent,
                ),
                title: Text(l10n.reminderTime, style: textTheme.labelLarge),
                trailing: Text(
                  time,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () => pickReminderTime(context, ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        InfoBanner(
          text: isOn ? l10n.reminderNoteAt(time) : l10n.reminderNoteOff,
        ),
      ],
    );
  }
}
