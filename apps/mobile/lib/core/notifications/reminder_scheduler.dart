import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/notifications/reminder_planner.dart';
import 'package:timezone/timezone.dart' as tz;

/// Puts [PlannedReminder]s on the phone. An interface so tests and
/// platforms without notifications use a fake.
abstract interface class ReminderScheduler {
  /// Sets up the plugin. [onOpen] gets the route of a tapped reminder
  /// while the app runs. Returns the route of the reminder that launched
  /// the app, if one did.
  Future<String?> init({required void Function(String route) onOpen});

  /// Asks the phone to allow notifications (Android 13+, iOS).
  Future<bool> requestPermission();

  /// Replaces every scheduled reminder with [reminders].
  Future<void> replaceAll(
    List<PlannedReminder> reminders, {
    required String channelName,
    required String channelDescription,
  });
}

/// [ReminderScheduler] on flutter_local_notifications. Uses inexact
/// alarms, so Android needs no exact-alarm permission; a reminder may
/// come a few minutes late.
class LocalReminderScheduler implements ReminderScheduler {
  new([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'study_reminders';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _isReady = false;

  @override
  Future<String?> init({required void Function(String route) onOpen}) async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final route = response.payload;
          if (route != null && route.startsWith('/')) {
            onOpen(route);
          }
        },
      );
      _isReady = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final route = launch?.notificationResponse?.payload;
      final isLaunch = launch?.didNotificationLaunchApp ?? false;
      return isLaunch && route != null && route.startsWith('/') ? route : null;
    } on Exception catch (error) {
      _log('init', error);
      return null;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final android = _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
          return await android?.requestNotificationsPermission() ?? false;
        case TargetPlatform.iOS:
          final ios = _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >();
          final isAllowed = await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          );
          return isAllowed ?? false;
        case TargetPlatform.fuchsia:
        case TargetPlatform.linux:
        case TargetPlatform.macOS:
        case TargetPlatform.windows:
          return false;
      }
    } on Exception catch (error) {
      _log('requestPermission', error);
      return false;
    }
  }

  @override
  Future<void> replaceAll(
    List<PlannedReminder> reminders, {
    required String channelName,
    required String channelDescription,
  }) async {
    if (!_isReady) {
      return;
    }
    try {
      await _plugin.cancelAll();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      for (final reminder in reminders) {
        await _plugin.zonedSchedule(
          id: reminder.id,
          title: reminder.title,
          body: reminder.body,
          // An exact instant: DateTime already applied the phone's time
          // zone and daylight saving, so UTC needs no zone database.
          scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: reminder.route,
        );
      }
    } on Exception catch (error) {
      _log('replaceAll', error);
    }
  }

  void _log(String step, Object error) => developer.log(
    'Study reminders: $step failed',
    name: 'reminders',
    error: error,
  );
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalReminderScheduler(),
);
