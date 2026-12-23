import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/data/today_plan.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/notifications/reminder_sync.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';

import 'fake_reminder_scheduler.dart';

const _os = Course(
  id: 1,
  code: 'CS301',
  name: 'Operating Systems',
  nameAr: 'نظم التشغيل',
);
const _item = PlanItem(
  topicId: 7,
  position: 1,
  action: PlanAction.practice,
  minutes: 30,
  mastery: 0.4,
);

void main() {
  late FakeReminderScheduler scheduler;

  Future<ProviderContainer> start({Map<String, Object>? saved}) async {
    SharedPreferences.setMockInitialValues(
      saved ??
          <String, Object>{
            'reminders.daily_on': true,
            'reminders.allowed': true,
          },
    );
    final container = ProviderContainer(
      overrides: [
        reminderSchedulerProvider.overrideWithValue(scheduler),
        reminderClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 23, 10),
        ),
        coursesProvider.overrideWith((ref) async => const <Course>[_os]),
        todayPlanProvider.overrideWith(
          (ref, isArabic) async => <CoursePlan>[
            CoursePlan(
              _os,
              const <PlanItem>[_item],
              <int, String>{7: isArabic ? 'جدولة المعالج' : 'CPU Scheduling'},
            ),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(reminderSyncProvider, (_, _) {});
    await settle(container);
    return container;
  }

  setUp(() => scheduler = FakeReminderScheduler());

  test('schedules daily and exam reminders from the plan', () async {
    final container = await start();

    final daily = scheduler.last.where((r) => r.route == '/plan').toList();
    expect(daily, hasLength(7));
    expect(daily.first.body, '30 دقيقة النهارده، هنبدأ بـ جدولة المعالج.');
    // The seeded session has an exam for course 1 in 12 days.
    final exams = scheduler.last.where((r) => r.route == '/progress');
    expect(exams, hasLength(2));
    expect(exams.first.title, 'امتحان نظم التشغيل قرّب');
    expect(scheduler.channelName, 'تذكيرات المذاكرة');
    expect(container.read(pendingReminderRouteProvider), isNull);
  });

  test('switching language reschedules in English', () async {
    final container = await start();
    container.read(localeProvider.notifier).selectLocale(const Locale('en'));
    await settle(container);

    expect(
      scheduler.last.first.body,
      '30 min today, starting with CPU Scheduling.',
    );
  });

  test("finishing today's plan moves the first reminder to tomorrow", () async {
    final container = await start();
    container.read(sessionProvider.notifier).toggleTask(planTaskKey(1, _item));
    await settle(container);

    final daily = scheduler.last.where((r) => r.route == '/plan').toList();
    expect(daily.first.at, DateTime(2026, 12, 24, 20));
  });

  test('turning reminders off clears them', () async {
    final container = await start();
    final notifier = container.read(reminderSettingsProvider.notifier);
    await notifier.setDailyOn(isOn: false);
    await notifier.setExamOn(isOn: false);
    await settle(container);

    expect(scheduler.last, isEmpty);
  });

  test('nothing is scheduled before the phone allows it', () async {
    await start(saved: <String, Object>{});
    expect(scheduler.last, isEmpty);
  });

  test('a reminder that launched the app is kept for the splash', () async {
    scheduler.launchRoute = '/plan';
    final container = await start();
    expect(container.read(pendingReminderRouteProvider), '/plan');
    expect(
      container.read(pendingReminderRouteProvider.notifier).take(),
      '/plan',
    );
    expect(container.read(pendingReminderRouteProvider), isNull);
  });

  test('identical reminders are not sent to the phone twice', () async {
    final container = await start();
    final count = scheduler.calls.length;
    container.read(sessionProvider.notifier).setUserName('Someone else');
    await settle(container);
    expect(scheduler.calls, hasLength(count));
  });
}

/// Lets the async providers and the queued plugin calls finish.
Future<void> settle(ProviderContainer container) async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
    container.read(reminderSyncProvider);
    await container.read(reminderQueueProvider).idle;
  }
}
