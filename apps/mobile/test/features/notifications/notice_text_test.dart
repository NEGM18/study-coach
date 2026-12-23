import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/notifications/domain/app_notice.dart';
import 'package:study_coach/features/notifications/presentation/notice_text.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

AppNotice _notice(NoticeKind kind, Map<String, Object?> data) => AppNotice(
  id: 1,
  kind: kind,
  courseId: 2,
  lectureId: 41,
  data: data,
  createdAt: DateTime(2026, 12, 23, 15),
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));
  final today = DateTime(2027, 1, 7, 9);

  test('lecture ready names the lecture and the course', () {
    final text = noticeText(
      _notice(NoticeKind.lectureReady, <String, Object?>{
        'lecture_title': 'Lecture 7',
      }),
      en,
      today: today,
      courseName: 'Operating Systems',
    );
    expect(text.title, '“Lecture 7” is ready');
    expect(text.body, contains('Operating Systems'));
    expect(
      noticeText(
        _notice(NoticeKind.lectureReady, const {}),
        en,
        today: today,
      ).title,
      en.noticeLectureReadyGeneric,
    );
  });

  test('lecture failed says what to do', () {
    final text = noticeText(
      _notice(NoticeKind.lectureFailed, <String, Object?>{
        'lecture_title': 'Lecture 8',
      }),
      ar,
      today: today,
    );
    expect(text.title, contains('Lecture 8'));
    expect(text.body, ar.noticeLectureFailedBody);
  });

  test('plan updated tells which topic moved and to what', () {
    final text = noticeText(
      _notice(NoticeKind.planUpdated, <String, Object?>{
        'topic_name': 'Deadlocks',
        'mastery': 0.4,
        'action': 'practice',
        'position': 1,
      }),
      en,
      today: today,
      courseName: 'Operating Systems',
    );
    expect(text.title, 'Operating Systems plan updated');
    expect(
      text.body,
      'After your answers on Deadlocks (40%), '
      "it's now step 1 of your plan: Practice.",
    );
    expect(
      noticeText(
        _notice(NoticeKind.planUpdated, const {}),
        en,
        today: today,
      ).body,
      en.noticePlanBody,
    );
  });

  test('exam soon counts the days from today', () {
    String title(String examOn) => noticeText(
      _notice(NoticeKind.examSoon, <String, Object?>{'exam_on': examOn}),
      en,
      today: today,
      courseName: 'OS',
    ).title;
    expect(title('2027-01-10'), 'OS exam in 3 days');
    expect(title('2027-01-08'), 'Your OS exam is tomorrow');
    expect(title('2027-01-07'), 'Your OS exam is today');
    expect(title('2027-01-05'), 'OS exam day has passed');
  });

  test('age reads like a chat', () {
    final now = DateTime(2026, 12, 23, 15);
    expect(noticeAge(now, now, en), en.noticeJustNow);
    expect(
      noticeAge(now.subtract(const Duration(minutes: 20)), now, en),
      '20 min ago',
    );
    expect(
      noticeAge(now.subtract(const Duration(hours: 3)), now, en),
      '3 h ago',
    );
    expect(
      noticeAge(now.subtract(const Duration(days: 2)), now, en),
      '2 d ago',
    );
  });
}
