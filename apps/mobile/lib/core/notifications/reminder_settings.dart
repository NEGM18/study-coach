import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';

/// The student's reminder choices. Saved on the phone, so they survive a
/// restart (the rest of the session state is in memory only).
class ReminderSettings {
  const new({
    required this.isDailyOn,
    required this.isExamOn,
    required this.isAllowed,
    required this.hour,
    required this.minute,
  });

  /// Daily reminder off until the student turns it on, exam reminders on,
  /// 8 PM as the setup screen promises.
  static const ReminderSettings defaults = ReminderSettings(
    isDailyOn: false,
    isExamOn: true,
    isAllowed: false,
    hour: 20,
    minute: 0,
  );

  /// One reminder a day at [hour]:[minute] for the day's study plan.
  final bool isDailyOn;

  /// Reminders 3 days and 1 day before each exam date.
  final bool isExamOn;

  /// The phone allowed notifications the last time we asked.
  final bool isAllowed;

  final int hour;
  final int minute;

  ReminderSettings copyWith({
    bool? isDailyOn,
    bool? isExamOn,
    bool? isAllowed,
    int? hour,
    int? minute,
  }) => ReminderSettings(
    isDailyOn: isDailyOn ?? this.isDailyOn,
    isExamOn: isExamOn ?? this.isExamOn,
    isAllowed: isAllowed ?? this.isAllowed,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
  );
}

/// Reads and writes [ReminderSettings] with shared_preferences.
class ReminderSettingsStore {
  const new();

  static const String _dailyKey = 'reminders.daily_on';
  static const String _examKey = 'reminders.exam_on';
  static const String _allowedKey = 'reminders.allowed';
  static const String _hourKey = 'reminders.hour';
  static const String _minuteKey = 'reminders.minute';

  Future<ReminderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    const fallback = ReminderSettings.defaults;
    return ReminderSettings(
      isDailyOn: prefs.getBool(_dailyKey) ?? fallback.isDailyOn,
      isExamOn: prefs.getBool(_examKey) ?? fallback.isExamOn,
      isAllowed: prefs.getBool(_allowedKey) ?? fallback.isAllowed,
      hour: prefs.getInt(_hourKey) ?? fallback.hour,
      minute: prefs.getInt(_minuteKey) ?? fallback.minute,
    );
  }

  Future<void> save(ReminderSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dailyKey, settings.isDailyOn);
    await prefs.setBool(_examKey, settings.isExamOn);
    await prefs.setBool(_allowedKey, settings.isAllowed);
    await prefs.setInt(_hourKey, settings.hour);
    await prefs.setInt(_minuteKey, settings.minute);
  }
}

final reminderSettingsStoreProvider = Provider<ReminderSettingsStore>(
  (ref) => const ReminderSettingsStore(),
);

/// Holds [ReminderSettings]; turning a reminder on asks the phone for
/// permission first (Android 13+ and iOS show a prompt).
class ReminderSettingsController extends AsyncNotifier<ReminderSettings> {
  @override
  Future<ReminderSettings> build() async {
    try {
      return await ref.read(reminderSettingsStoreProvider).load();
    } on Exception {
      return ReminderSettings.defaults;
    }
  }

  ReminderSettings get _current => state.value ?? ReminderSettings.defaults;

  /// Turns the daily reminder on or off. Returns false when the phone
  /// refused notifications, in which case the reminder stays off.
  Future<bool> setDailyOn({required bool isOn}) => _setSwitch(
    isOn: isOn,
    apply: (s, on) => s.copyWith(isDailyOn: on),
  );

  /// Turns the exam reminders on or off, like [setDailyOn].
  Future<bool> setExamOn({required bool isOn}) => _setSwitch(
    isOn: isOn,
    apply: (s, on) => s.copyWith(isExamOn: on),
  );

  Future<void> setTime({required int hour, required int minute}) =>
      _save(_current.copyWith(hour: hour, minute: minute));

  Future<bool> _setSwitch({
    required bool isOn,
    required ReminderSettings Function(ReminderSettings, bool) apply,
  }) async {
    if (!isOn) {
      await _save(apply(_current, false));
      return true;
    }
    final isAllowed = await ref
        .read(reminderSchedulerProvider)
        .requestPermission();
    final next = apply(_current, isAllowed).copyWith(isAllowed: isAllowed);
    await _save(next);
    return isAllowed;
  }

  Future<void> _save(ReminderSettings next) async {
    state = AsyncData<ReminderSettings>(next);
    try {
      await ref.read(reminderSettingsStoreProvider).save(next);
    } on Exception {
      // Keep the in-memory choice even if the phone storage failed.
    }
  }
}

final reminderSettingsProvider =
    AsyncNotifierProvider<ReminderSettingsController, ReminderSettings>(
      ReminderSettingsController.new,
    );
