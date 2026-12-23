/// The route the Study Coach watch opens when the student says yes to
/// "Do you have 2 minutes?": studycoach://app/session/quick?minutes=2.
const String quickSessionRoutePath = '/session/quick';

/// Session length when the link gives none.
const int defaultQuickSessionMinutes = 2;

/// About 40 seconds a question, so 2 minutes gives 3 questions.
int questionsForMinutes(int minutes) => (minutes * 3 ~/ 2).clamp(1, 10);

/// What a quick session will cover: one course, a few questions.
class QuickSessionPlan {
  const new({required this.courseId, required this.questionCount});

  final int courseId;
  final int questionCount;
}

/// Average mastery over a course's topics, or null when there is none yet.
double? averageMastery(Map<int, double> masteryByTopic) {
  if (masteryByTopic.isEmpty) {
    return null;
  }
  final total = masteryByTopic.values.fold<double>(0, (sum, v) => sum + v);
  return total / masteryByTopic.length;
}

/// Picks the course the student is weakest in, so the two minutes go where
/// they help most. A course with no mastery yet counts as halfway (0.5).
/// Returns null when there is no course to pick.
QuickSessionPlan? planQuickSession({
  required List<int> courseIds,
  required Map<int, double> averageByCourse,
  required int minutes,
}) {
  if (courseIds.isEmpty) {
    return null;
  }
  var weakest = courseIds.first;
  var weakestScore = averageByCourse[weakest] ?? _unknownMastery;
  for (final id in courseIds.skip(1)) {
    final score = averageByCourse[id] ?? _unknownMastery;
    if (score < weakestScore) {
      weakest = id;
      weakestScore = score;
    }
  }
  return QuickSessionPlan(
    courseId: weakest,
    questionCount: questionsForMinutes(minutes),
  );
}

const double _unknownMastery = 0.5;
