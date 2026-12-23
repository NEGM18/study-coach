import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/notifications/domain/app_notice.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// A notice's words, in the app's language.
class NoticeText {
  const new(this.title, this.body);

  final String title;
  final String body;
}

/// Builds the text of [notice]. [courseName] is the course's name in the
/// app's language, when known; [today] counts the days to an exam.
NoticeText noticeText(
  AppNotice notice,
  AppLocalizations l10n, {
  required DateTime today,
  String? courseName,
}) => switch (notice.kind) {
  NoticeKind.lectureReady => NoticeText(
    notice.lectureTitle == null
        ? l10n.noticeLectureReadyGeneric
        : l10n.noticeLectureReadyNamed(notice.lectureTitle!),
    courseName == null
        ? l10n.noticeLectureReadyBody
        : l10n.noticeLectureReadyIn(courseName),
  ),
  NoticeKind.lectureFailed => NoticeText(
    notice.lectureTitle == null
        ? l10n.noticeLectureFailedGeneric
        : l10n.noticeLectureFailedNamed(notice.lectureTitle!),
    l10n.noticeLectureFailedBody,
  ),
  NoticeKind.planUpdated => NoticeText(
    courseName == null
        ? l10n.planUpdatedTitle
        : l10n.noticePlanCourseTitle(courseName),
    _planBody(notice, l10n),
  ),
  NoticeKind.examSoon => NoticeText(
    _examTitle(notice, l10n, today, courseName),
    l10n.noticeExamSoonBody,
  ),
};

String _planBody(AppNotice notice, AppLocalizations l10n) {
  final topic = notice.topicName;
  final step = notice.planPosition;
  final mastery = notice.mastery;
  final action = switch (notice.planAction) {
    'assess' => l10n.actionAssess,
    'practice' => l10n.actionPractice,
    'review' => l10n.actionReview,
    _ => null,
  };
  if (topic == null || step == null || mastery == null || action == null) {
    return l10n.noticePlanBody;
  }
  return l10n.noticePlanTopicBody(topic, percent(mastery), step, action);
}

String _examTitle(
  AppNotice notice,
  AppLocalizations l10n,
  DateTime today,
  String? courseName,
) {
  final days = notice.daysUntilExam(today);
  if (days == null) {
    return l10n.notifications;
  }
  if (courseName == null) {
    return l10n.noticeExamTitle(days < 0 ? 0 : days);
  }
  return switch (days) {
    < 0 => l10n.noticeExamPassed(courseName),
    0 => l10n.noticeExamToday(courseName),
    1 => l10n.noticeExamTomorrow(courseName),
    _ => l10n.noticeExamInDays(courseName, days),
  };
}

/// "Just now", "20 min ago", "3 h ago", "2 d ago".
String noticeAge(DateTime at, DateTime now, AppLocalizations l10n) {
  final age = now.difference(at);
  if (age.inMinutes < 1) {
    return l10n.noticeJustNow;
  }
  if (age.inHours < 1) {
    return l10n.noticeMinutesAgo(age.inMinutes);
  }
  if (age.inDays < 1) {
    return l10n.noticeHoursAgo(age.inHours);
  }
  return l10n.noticeDaysAgo(age.inDays);
}
