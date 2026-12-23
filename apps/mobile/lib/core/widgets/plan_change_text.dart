import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/data/week_plan.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// "You got 2/5 in Deadlocks, so we added 15 min and moved Trees review to
/// Thursday." Built from the reason and the items the server recorded.
///
/// The cause named is the one that explains the changed items: a quiz on a
/// changed topic first, then a new exam date, then a new daily goal, then
/// any quiz. Returns null when the change has nothing to say.
String? planChangeText(
  PlanChange change, {
  required AppLocalizations l10n,
  required String today,
  required String locale,
  required String Function(int topicId) topicName,
  required String Function(int courseId) courseName,
}) {
  if (change.items.isEmpty) {
    return null;
  }
  final changedTopics = <int>{for (final item in change.items) item.topicId};
  PlanQuizResult? quiz;
  for (final result in change.quizResults) {
    if (changedTopics.contains(result.topicId)) {
      quiz = result;
      break;
    }
  }
  final exam = change.examChanges.firstOrNull;
  final dailyGoal = change.dailyMinutesTo;
  if (quiz == null && exam == null && dailyGoal == null) {
    quiz = change.quizResults.firstOrNull;
  }
  final String why;
  if (quiz != null) {
    why = l10n.planWhyQuiz(
      '${quiz.correct}/${quiz.total}',
      topicName(quiz.topicId),
    );
  } else if (exam != null) {
    final examOn = exam.$2;
    why = examOn == null
        ? l10n.planWhyExamRemoved(courseName(exam.$1))
        : l10n.planWhyExam(
            courseName(exam.$1),
            intl.DateFormat.MMMd(locale).format(DateTime.parse(examOn)),
          );
  } else if (dailyGoal != null) {
    why = l10n.planWhyDailyGoal(dailyGoal);
  } else {
    return null;
  }
  final parts = <String>[];
  final focus = quiz?.topicId;
  final minutes = change.items
      .where((item) => !item.isFollowUp)
      .where((item) => focus == null || item.topicId == focus)
      .fold<int>(0, (sum, item) => sum + item.minutesDelta);
  if (minutes > 0) {
    parts.add(l10n.planDidAdd(minutes));
  } else if (minutes < 0) {
    parts.add(l10n.planDidCut(-minutes));
  }
  final moved =
      change.items
          .where((item) => item.isMove && item.topicId != focus)
          .firstOrNull ??
      change.items.where((item) => item.isMove).firstOrNull;
  if (moved != null) {
    final action = moved.toAction ?? moved.fromAction ?? PlanAction.review;
    parts.add(
      l10n.planDidMove(
        planTaskName(l10n, action, topicName(moved.topicId)),
        planDayName(l10n, moved.toDate!, today: today, locale: locale),
      ),
    );
  }
  if (parts.isEmpty) {
    parts.add(l10n.planDidReorder);
  }
  return l10n.planChangeSentence(why, parts.join(l10n.planJoin));
}

/// "Trees review", "Deadlocks practice".
String planTaskName(AppLocalizations l10n, PlanAction action, String topic) =>
    switch (action) {
      PlanAction.assess => l10n.planTaskAssess(topic),
      PlanAction.practice => l10n.planTaskPractice(topic),
      PlanAction.review => l10n.planTaskReview(topic),
    };

/// "today", "tomorrow" or the weekday's name.
String planDayName(
  AppLocalizations l10n,
  String date, {
  required String today,
  required String locale,
}) {
  final day = DateTime.parse(date);
  final gap = day.difference(DateTime.parse(today)).inDays;
  if (gap == 0) {
    return l10n.planDayToday;
  }
  if (gap == 1) {
    return l10n.planDayTomorrow;
  }
  return intl.DateFormat.EEEE(locale).format(day);
}

/// The week plan's latest change as one sentence, with topic and course
/// names read from the providers. Shared with the quiz results screen.
String? planChangeTextFor(
  BuildContext context,
  WidgetRef ref,
  PlanChange change, {
  required String today,
}) {
  final l10n = AppLocalizations.of(context);
  final isArabic = isArabicContext(context);
  final courses = ref.watch(coursesProvider).value ?? const <Course>[];
  final courseIds = <int>{
    for (final item in change.items) item.courseId,
    for (final result in change.quizResults) result.courseId,
    for (final exam in change.examChanges) exam.$1,
  };
  final topics = <int, String>{
    for (final courseId in courseIds)
      for (final topic
          in ref.watch(topicsProvider(courseId)).value ?? const <Topic>[])
        topic.id: topic.displayName(isArabic: isArabic),
  };
  return planChangeText(
    change,
    l10n: l10n,
    today: today,
    locale: Localizations.localeOf(context).toLanguageTag(),
    topicName: (id) => topics[id] ?? '',
    courseName: (id) =>
        courses
            .where((course) => course.id == id)
            .firstOrNull
            ?.displayName(isArabic: isArabic) ??
        '',
  );
}
