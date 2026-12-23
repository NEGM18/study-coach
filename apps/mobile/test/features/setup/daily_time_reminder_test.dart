import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/notifications/reminder_widgets.dart';
import 'package:study_coach/features/setup/presentation/setup_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import '../../core/notifications/fake_reminder_scheduler.dart';

void main() {
  late FakeReminderScheduler scheduler;

  Future<ProviderContainer> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [reminderSchedulerProvider.overrideWithValue(scheduler)],
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: DailyTimeScreen(isSetup: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(DailyTimeScreen)),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    scheduler = FakeReminderScheduler();
  });

  testWidgets('the switch turns the daily reminder on and off', (tester) async {
    final container = await pumpScreen(tester);
    expect(
      find.text(
        'The daily reminder is off. You can turn it on here or in your profile.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(ReminderControls.switchKey));
    await tester.pumpAndSettle();

    expect(scheduler.permissionAsks, 1);
    expect(container.read(reminderSettingsProvider).value!.isDailyOn, isTrue);
    expect(find.text("We'll remind you every day at 8:00 PM."), findsOneWidget);

    await tester.tap(find.byKey(ReminderControls.switchKey));
    await tester.pumpAndSettle();
    expect(container.read(reminderSettingsProvider).value!.isDailyOn, isFalse);
  });

  testWidgets('a refused permission says how to fix it', (tester) async {
    scheduler.isAllowed = false;
    final container = await pumpScreen(tester);

    await tester.tap(find.byKey(ReminderControls.switchKey));
    await tester.pumpAndSettle();

    expect(container.read(reminderSettingsProvider).value!.isDailyOn, isFalse);
    expect(
      find.text(
        'Notifications are off for Study Coach. Turn them on in your phone settings.',
      ),
      findsOneWidget,
    );
  });
}
