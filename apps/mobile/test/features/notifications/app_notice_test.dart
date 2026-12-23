import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/notifications/domain/app_notice.dart';

Map<String, Object?> _row(int id, String kind, {Object? readAt}) =>
    <String, Object?>{
      'notification_id': id,
      'kind': kind,
      'course_id': 2,
      'lecture_id': kind.startsWith('lecture') ? 41 : null,
      'data': <String, Object?>{
        'lecture_title': ' Lecture 7 ',
        'topic_name': 'Deadlocks',
        'action': 'practice',
        'position': 1,
        'mastery': 0.4,
        'exam_on': '2027-01-10',
      },
      'created_at': '2026-12-23T15:00:00Z',
      'read_at': readAt,
      'is_read': readAt != null,
    };

void main() {
  test('reads a server row and its details', () {
    final notice = AppNotice.fromRow(_row(7, 'lecture_ready'))!;
    expect(notice.id, 7);
    expect(notice.kind, NoticeKind.lectureReady);
    expect(notice.courseId, 2);
    expect(notice.lectureId, 41);
    expect(notice.lectureTitle, 'Lecture 7');
    expect(notice.isRead, isFalse);
    expect(notice.createdAt.toUtc(), DateTime.utc(2026, 12, 23, 15));
  });

  test('a kind this app does not know is skipped', () {
    final notices = AppNotice.fromRows(<Map<String, Object?>>[
      _row(1, 'promo'),
      _row(2, 'plan_updated'),
    ]);
    expect(notices.map((n) => n.id), <int>[2]);
  });

  test('each kind opens its screen', () {
    expect(AppNotice.fromRow(_row(1, 'lecture_ready'))!.route, '/lectures/41');
    expect(AppNotice.fromRow(_row(1, 'lecture_failed'))!.route, '/lectures/41');
    expect(AppNotice.fromRow(_row(1, 'plan_updated'))!.route, '/plan');
    expect(AppNotice.fromRow(_row(1, 'exam_soon'))!.route, '/progress');
  });

  test('days to the exam count calendar days', () {
    final notice = AppNotice.fromRow(_row(1, 'exam_soon'))!;
    expect(notice.daysUntilExam(DateTime(2027, 1, 7, 23, 50)), 3);
    expect(notice.daysUntilExam(DateTime(2027, 1, 10, 8)), 0);
  });

  test('the feed keeps its unread count in step', () {
    final feed = NoticeFeed.fromJson(<String, Object?>{
      'items': <Object?>[
        _row(3, 'lecture_ready'),
        _row(2, 'plan_updated'),
        _row(1, 'exam_soon', readAt: '2026-12-23T16:00:00Z'),
      ],
      'unread_count': 2,
    });
    expect(feed.isAvailable, isTrue);
    final opened = feed.markRead(3);
    expect(opened.unreadCount, 1);
    expect(opened.items.first.isRead, isTrue);
    expect(opened.markRead(3).unreadCount, 1, reason: 'opening twice');
    expect(opened.markRead(1).unreadCount, 1, reason: 'already read');
    expect(feed.markAllRead().unreadCount, 0);
    expect(feed.markAllRead().items.every((n) => n.isRead), isTrue);
  });

  test('a server without notifications yet says so', () {
    final feed = NoticeFeed.fromJson(<String, Object?>{
      'items': <Object?>[],
      'unread_count': 0,
      'is_available': false,
    });
    expect(feed.isAvailable, isFalse);
    expect(feed.items, isEmpty);
  });
}
