import 'package:study_coach/core/notifications/reminder_planner.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';

/// Records what the app would put on the phone.
class FakeReminderScheduler implements ReminderScheduler {
  bool isAllowed = true;
  int permissionAsks = 0;
  String? launchRoute;
  void Function(String route)? onOpen;
  final List<List<PlannedReminder>> calls = <List<PlannedReminder>>[];
  String? channelName;
  final List<PhoneAlert> alerts = <PhoneAlert>[];

  List<PlannedReminder> get last =>
      calls.isEmpty ? const <PlannedReminder>[] : calls.last;

  @override
  Future<String?> init({required void Function(String route) onOpen}) async {
    this.onOpen = onOpen;
    return launchRoute;
  }

  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return isAllowed;
  }

  @override
  Future<void> replaceAll(
    List<PlannedReminder> reminders, {
    required String channelName,
    required String channelDescription,
  }) async {
    this.channelName = channelName;
    calls.add(reminders);
  }

  @override
  Future<void> showNow(
    PhoneAlert alert, {
    required String channelName,
    required String channelDescription,
  }) async {
    alerts.add(alert);
  }
}
