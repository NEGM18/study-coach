import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';

import 'fake_reminder_scheduler.dart';

void main() {
  late FakeReminderScheduler scheduler;

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [reminderSchedulerProvider.overrideWithValue(scheduler)],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    scheduler = FakeReminderScheduler();
  });

  test('starts with the daily reminder off at 8 PM', () async {
    final settings = await makeContainer().read(
      reminderSettingsProvider.future,
    );
    expect(settings.isDailyOn, isFalse);
    expect(settings.isExamOn, isTrue);
    expect(settings.isAllowed, isFalse);
    expect((settings.hour, settings.minute), (20, 0));
  });

  test('turning on asks the phone and is saved for the next start', () async {
    final container = makeContainer();
    await container.read(reminderSettingsProvider.future);
    final notifier = container.read(reminderSettingsProvider.notifier);

    expect(await notifier.setDailyOn(isOn: true), isTrue);
    await notifier.setTime(hour: 7, minute: 15);
    expect(scheduler.permissionAsks, 1);

    final restarted = await makeContainer().read(
      reminderSettingsProvider.future,
    );
    expect(restarted.isDailyOn, isTrue);
    expect(restarted.isAllowed, isTrue);
    expect((restarted.hour, restarted.minute), (7, 15));
  });

  test('a refused permission keeps the reminder off', () async {
    scheduler.isAllowed = false;
    final container = makeContainer();
    await container.read(reminderSettingsProvider.future);
    final notifier = container.read(reminderSettingsProvider.notifier);

    expect(await notifier.setDailyOn(isOn: true), isFalse);
    final settings = container.read(reminderSettingsProvider).value!;
    expect(settings.isDailyOn, isFalse);
    expect(settings.isAllowed, isFalse);
  });

  test('turning off never asks the phone', () async {
    final container = makeContainer();
    await container.read(reminderSettingsProvider.future);
    final notifier = container.read(reminderSettingsProvider.notifier);
    await notifier.setDailyOn(isOn: true);

    expect(await notifier.setDailyOn(isOn: false), isTrue);
    expect(await notifier.setExamOn(isOn: false), isTrue);
    expect(scheduler.permissionAsks, 1);
    final settings = container.read(reminderSettingsProvider).value!;
    expect(settings.isDailyOn, isFalse);
    expect(settings.isExamOn, isFalse);
  });

  test('lecture and plan alerts are on, but ring only once allowed', () async {
    final container = makeContainer();
    final settings = await container.read(reminderSettingsProvider.future);
    expect(settings.isLectureReadyOn, isTrue);
    expect(settings.isPlanUpdatedOn, isTrue);
    expect(settings.showsLectureAlerts, isFalse);

    final notifier = container.read(reminderSettingsProvider.notifier);
    expect(await notifier.setLectureReadyOn(isOn: true), isTrue);
    expect(scheduler.permissionAsks, 1);
    expect(
      container.read(reminderSettingsProvider).value!.showsLectureAlerts,
      isTrue,
    );
    await notifier.setPlanUpdatedOn(isOn: false);
    final saved = await const ReminderSettingsStore().load();
    expect(saved.isLectureReadyOn, isTrue);
    expect(saved.isPlanUpdatedOn, isFalse);
    expect(saved.isAllowed, isTrue);
  });
}
