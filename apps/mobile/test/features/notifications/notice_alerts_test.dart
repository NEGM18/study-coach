import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/notifications/reminder_scheduler.dart';
import 'package:study_coach/core/notifications/reminder_settings.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/notifications/data/notifications_repository.dart';
import 'package:study_coach/features/notifications/presentation/notice_alerts.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';

import '../../core/notifications/fake_reminder_scheduler.dart';

AppNotice _notice(
  int id,
  NoticeKind kind,
  DateTime at, {
  bool isRead = false,
}) => AppNotice(
  id: id,
  kind: kind,
  courseId: 1,
  lectureId: 41,
  data: const <String, Object?>{'lecture_title': 'Lecture 7'},
  createdAt: at,
  isRead: isRead,
);

/// Answers with whatever [feed] holds now.
class _FakeRepository implements NotificationsRepository {
  NoticeFeed feed = NoticeFeed.empty;
  int fetches = 0;

  @override
  Future<NoticeFeed> fetch() async {
    fetches++;
    return feed;
  }

  @override
  Future<int> markRead([List<int>? ids]) async => 0;
}

const _os = Course(
  id: 1,
  code: 'CS301',
  name: 'Operating Systems',
  nameAr: 'نظم التشغيل',
);

void main() {
  final t0 = DateTime.utc(2026, 12, 23, 12);
  const on = ReminderSettings(
    isDailyOn: false,
    isExamOn: true,
    isAllowed: true,
    hour: 20,
    minute: 0,
  );

  group('noticesToAlert', () {
    final feed = NoticeFeed(
      items: <AppNotice>[
        _notice(5, NoticeKind.lectureReady, t0.add(const Duration(hours: 2))),
        _notice(4, NoticeKind.planUpdated, t0.add(const Duration(hours: 1))),
        _notice(3, NoticeKind.examSoon, t0.add(const Duration(hours: 1))),
        _notice(
          2,
          NoticeKind.lectureFailed,
          t0.add(const Duration(minutes: 30)),
          isRead: true,
        ),
        _notice(1, NoticeKind.lectureReady, t0),
      ],
      unreadCount: 4,
    );

    test('rings for new lecture and plan notices, newest first', () {
      final due = noticesToAlert(feed, alertedUntil: t0, settings: on);
      expect(due.map((n) => n.id), <int>[5, 4]);
    });

    test('follows each switch, and nothing without permission', () {
      expect(
        noticesToAlert(
          feed,
          alertedUntil: t0,
          settings: on.copyWith(isLectureReadyOn: false),
        ).map((n) => n.id),
        <int>[4],
      );
      expect(
        noticesToAlert(
          feed,
          alertedUntil: t0,
          settings: on.copyWith(isPlanUpdatedOn: false),
        ).map((n) => n.id),
        <int>[5],
      );
      expect(
        noticesToAlert(
          feed,
          alertedUntil: t0,
          settings: on.copyWith(isAllowed: false),
        ),
        isEmpty,
      );
    });

    test('never more than three at once', () {
      final many = NoticeFeed(
        items: <AppNotice>[
          for (var i = 1; i <= 6; i++)
            _notice(i, NoticeKind.lectureReady, t0.add(Duration(minutes: i))),
        ],
        unreadCount: 6,
      );
      expect(
        noticesToAlert(many, alertedUntil: t0, settings: on).map((n) => n.id),
        <int>[6, 5, 4],
      );
    });

    test('the mark moves to the newest notice only', () {
      expect(alertMark(feed, t0), t0.add(const Duration(hours: 2)));
      final later = t0.add(const Duration(days: 1));
      expect(alertMark(feed, later), later);
    });
  });

  group('NoticeWatcher', () {
    late FakeReminderScheduler scheduler;
    late _FakeRepository repository;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      scheduler = FakeReminderScheduler();
      repository = _FakeRepository();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reminders.allowed': true,
      });
    });

    ProviderContainer start() {
      final container = ProviderContainer(
        overrides: [
          reminderSchedulerProvider.overrideWithValue(scheduler),
          notificationsRepositoryProvider.overrideWithValue(repository),
          coursesProvider.overrideWith((ref) async => const <Course>[_os]),
          noticePollIntervalProvider.overrideWithValue(
            const Duration(hours: 1),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(sessionProvider.notifier)
          .startAccount(name: 'Omar', email: 'o@example.com');
      return container;
    }

    test('only runs for a real account', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(noticeWatcherProvider), isNull);
    });

    test(
      'rings once for a notice that arrives after the first check',
      () async {
        repository.feed = NoticeFeed(
          items: <AppNotice>[_notice(1, NoticeKind.lectureReady, t0)],
          unreadCount: 1,
        );
        final container = start();
        await container.read(coursesProvider.future);
        final watcher = container.read(noticeWatcherProvider)!;
        await watcher.poll();
        expect(scheduler.alerts, isEmpty, reason: 'older notices do not ring');

        repository.feed = NoticeFeed(
          items: <AppNotice>[
            _notice(
              2,
              NoticeKind.lectureReady,
              t0.add(const Duration(hours: 1)),
            ),
            _notice(1, NoticeKind.lectureReady, t0),
          ],
          unreadCount: 2,
        );
        await watcher.poll();
        expect(scheduler.alerts, hasLength(1));
        final alert = scheduler.alerts.single;
        expect(alert.id, PhoneAlert.idFor(2));
        expect(alert.route, '/lectures/41');
        expect(alert.title, contains('Lecture 7'));
        expect(container.read(unreadNoticeCountProvider), 2);

        await watcher.poll();
        expect(scheduler.alerts, hasLength(1), reason: 'not twice');
      },
    );

    test('a switched-off alert stays silent but the list updates', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reminders.allowed': true,
        'notices.lecture_ready_on': false,
        'notices.alerted_until': t0.toIso8601String(),
      });
      repository.feed = NoticeFeed(
        items: <AppNotice>[
          _notice(2, NoticeKind.lectureReady, t0.add(const Duration(hours: 1))),
        ],
        unreadCount: 1,
      );
      final container = start();
      await container.read(noticeWatcherProvider)!.poll();
      expect(scheduler.alerts, isEmpty);
      expect(container.read(unreadNoticeCountProvider), 1);
    });
  });
}
