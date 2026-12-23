import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/notifications/reminder_sync.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/notifications/presentation/notice_text.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// At most this many alerts at once; the rest wait in the list.
const int maxAlertsAtOnce = 3;

/// The unread notices that should ring the phone: "lecture ready" (and
/// "failed") and "plan updated", each only while its switch is on, and only
/// the ones the server wrote or updated after [alertedUntil]. Newest first.
List<AppNotice> noticesToAlert(
  NoticeFeed feed, {
  required DateTime alertedUntil,
  required ReminderSettings settings,
}) {
  bool wants(AppNotice notice) => switch (notice.kind) {
    NoticeKind.lectureReady ||
    NoticeKind.lectureFailed => settings.showsLectureAlerts,
    NoticeKind.planUpdated => settings.showsPlanAlerts,
    // The phone already has exam reminders (reminder_planner.dart).
    NoticeKind.examSoon => false,
  };
  final fresh = <AppNotice>[
    for (final notice in feed.items)
      if (!notice.isRead &&
          notice.createdAt.isAfter(alertedUntil) &&
          wants(notice))
        notice,
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return fresh.take(maxAlertsAtOnce).toList();
}

/// The newest notice time in [feed], or [current] when that is later.
DateTime alertMark(NoticeFeed feed, DateTime current) => feed.items.fold(
  current,
  (mark, notice) => notice.createdAt.isAfter(mark) ? notice.createdAt : mark,
);

/// Remembers, on the phone, up to which notice time alerts were shown, so a
/// notice rings once even across restarts.
class NoticeAlertMarkStore {
  const new();

  static const String _key = 'notices.alerted_until';

  Future<DateTime?> load() async {
    final prefs = await SharedPreferences.getInstance();
    return DateTime.tryParse(prefs.getString(_key) ?? '');
  }

  Future<void> save(DateTime mark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mark.toUtc().toIso8601String());
  }
}

final noticeAlertMarkStoreProvider = Provider<NoticeAlertMarkStore>(
  (ref) => const NoticeAlertMarkStore(),
);

/// How often the open app looks for new notices.
final noticePollIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 90),
);

/// Checks for new notices when the app opens or comes back to the front,
/// and every [noticePollIntervalProvider] while it is in front. New "lecture
/// ready" and "plan updated" notices also show as phone notifications.
///
/// There is no push service yet, so a notice that arrives while the app is
/// closed rings when the student next opens it.
class NoticeWatcher {
  new(this._ref);

  final Ref _ref;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  Future<void> _last = Future<void>.value();

  void start() {
    _lifecycle = AppLifecycleListener(onResume: _resume, onHide: _pause);
    _resume();
  }

  void dispose() {
    _pause();
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  void _resume() {
    _timer?.cancel();
    _timer = Timer.periodic(
      _ref.read(noticePollIntervalProvider),
      (_) => unawaited(poll()),
    );
    unawaited(poll());
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
  }

  /// Reloads the list and rings the phone for what is new. Checks run one
  /// after another, so a notice never rings twice.
  Future<void> poll() => _last = _last.then((_) => _check());

  Future<void> _check() async {
    try {
      final feed = await _ref.read(notificationsProvider.notifier).reload();
      if (feed != null) {
        await _alert(feed);
      }
    } on Object catch (error) {
      developer.log(
        'Notice check failed',
        name: 'study_coach.notices',
        error: error,
      );
    }
  }

  Future<void> _alert(NoticeFeed feed) async {
    final marks = _ref.read(noticeAlertMarkStoreProvider);
    final saved = await marks.load();
    final next = alertMark(feed, saved ?? DateTime.utc(2000));
    if (saved == null) {
      // First check on this phone: older notices are in the list, not rung.
      await marks.save(next);
      return;
    }
    final settings = await _ref.read(reminderSettingsProvider.future);
    final due = noticesToAlert(feed, alertedUntil: saved, settings: settings);
    if (next.isAfter(saved)) {
      await marks.save(next);
    }
    if (due.isEmpty) {
      return;
    }
    await _ref.read(reminderInitProvider.future);
    final locale = _ref.read(localeProvider);
    final l10n = lookupAppLocalizations(locale);
    final names = _courseNames(isArabic: locale.languageCode == 'ar');
    final scheduler = _ref.read(reminderSchedulerProvider);
    final now = DateTime.now();
    for (final notice in due) {
      final text = noticeText(
        notice,
        l10n,
        today: now,
        courseName: names[notice.courseId],
      );
      await scheduler.showNow(
        PhoneAlert(
          id: PhoneAlert.idFor(notice.id),
          title: text.title,
          body: text.body,
          route: notice.route,
        ),
        channelName: l10n.noticeAlertChannelName,
        channelDescription: l10n.noticeAlertChannelDescription,
      );
    }
  }

  Map<int, String> _courseNames({required bool isArabic}) => <int, String>{
    for (final Course course
        in _ref.read(coursesProvider).value ?? const <Course>[])
      course.id: course.displayName(isArabic: isArabic),
  };
}

/// Runs a [NoticeWatcher] while a real account is signed in. Watched once by
/// the app root.
final noticeWatcherProvider = Provider<NoticeWatcher?>((ref) {
  final isWatching = ref.watch(
    sessionProvider.select((s) => s.isSignedIn && s.hasServerAccount),
  );
  if (!isWatching) {
    return null;
  }
  final watcher = NoticeWatcher(ref)..start();
  ref.onDispose(watcher.dispose);
  return watcher;
});
