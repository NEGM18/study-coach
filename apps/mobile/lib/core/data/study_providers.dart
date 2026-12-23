import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

/// Read-side providers over [StudyCoachApi]. In demo mode the API object
/// itself falls back to simulated data, so screens never branch on it.

final coursesProvider = FutureProvider<List<Course>>((ref) async {
  final rows = await ref.watch(studyCoachApiProvider).getCourses();
  return rows.map(Course.fromJson).toList();
});

final FutureProviderFamily<Course?, int> courseProvider =
    FutureProvider.family<Course?, int>((ref, id) async {
      final courses = await ref.watch(coursesProvider.future);
      for (final course in courses) {
        if (course.id == id) {
          return course;
        }
      }
      return null;
    });

final FutureProviderFamily<List<Topic>, int> topicsProvider =
    FutureProvider.family<List<Topic>, int>((ref, courseId) async {
      final rows = await ref.watch(studyCoachApiProvider).getTopics(courseId);
      return rows.map(Topic.fromJson).toList();
    });

final FutureProviderFamily<List<Lecture>, int> lecturesProvider =
    FutureProvider.family<List<Lecture>, int>((ref, courseId) async {
      final rows = await ref
          .watch(studyCoachApiProvider)
          .getCourseLectures(courseId);
      final lectures = rows.map(Lecture.fromJson).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return lectures;
    });

/// Auto-disposed so opening a lecture always fetches its current status
/// instead of a cached "processing" from earlier.
final FutureProviderFamily<Lecture, int> lectureProvider = FutureProvider
    .autoDispose
    .family<Lecture, int>((ref, lectureId) async {
      final row = await ref.watch(studyCoachApiProvider).getLecture(lectureId);
      return Lecture.fromJson(row);
    });

final FutureProviderFamily<List<SummaryPoint>, int> summaryProvider =
    FutureProvider.family<List<SummaryPoint>, int>((ref, lectureId) async {
      final row = await ref
          .watch(studyCoachApiProvider)
          .getLectureSummary(lectureId);
      final points = (row['points'] as List<Object?>?) ?? const <Object?>[];
      return <SummaryPoint>[
        for (final point in points)
          if (point is Map)
            SummaryPoint.fromJson(Map<String, Object?>.from(point)),
      ];
    });

final FutureProviderFamily<List<TranscriptSegment>, int> transcriptProvider =
    FutureProvider.family<List<TranscriptSegment>, int>((ref, lectureId) async {
      final rows = await ref
          .watch(studyCoachApiProvider)
          .getLectureTranscript(lectureId);
      return rows.map(TranscriptSegment.fromJson).toList();
    });

final FutureProviderFamily<List<QuizQuestion>, int> questionsProvider =
    FutureProvider.family<List<QuizQuestion>, int>((ref, lectureId) async {
      final rows = await ref
          .watch(studyCoachApiProvider)
          .getLectureQuestions(lectureId);
      return rows.map(QuizQuestion.fromJson).toList();
    });

/// How many flashcards a lecture has, for its "N cards" button. The cards
/// themselves are read by the flashcards feature.
final FutureProviderFamily<int, int> flashcardCountProvider = FutureProvider
    .autoDispose
    .family<int, int>((ref, lectureId) async {
      final rows = await ref
          .watch(studyCoachApiProvider)
          .getLectureFlashcards(lectureId);
      return rows.length;
    });

final FutureProviderFamily<Readiness, int> readinessProvider =
    FutureProvider.family<Readiness, int>((ref, courseId) async {
      final row = await ref
          .watch(studyCoachApiProvider)
          .getReadiness(courseId, const <int>[]);
      return Readiness.fromJson(row);
    });

final FutureProviderFamily<Map<int, double>, int> masteryProvider =
    FutureProvider.family<Map<int, double>, int>((ref, courseId) async {
      final rows = await ref.watch(studyCoachApiProvider).getMastery(courseId);
      return <int, double>{
        for (final row in rows.map(TopicMastery.fromJson))
          row.topicId: row.mastery,
      };
    });

final FutureProviderFamily<List<PlanItem>, int> studyPlanProvider =
    FutureProvider.family<List<PlanItem>, int>((ref, courseId) async {
      final rows = await ref
          .watch(studyCoachApiProvider)
          .getStudyPlan(courseId);
      return rows.map(PlanItem.fromJson).toList()
        ..sort((a, b) => a.position.compareTo(b.position));
    });

/// A topic with its mastery, for "weakest first" lists.
class TopicProgress {
  const new({required this.topic, required this.mastery});

  final Topic topic;
  final double? mastery;
}

/// Topics of a course, weakest first; unassessed topics last.
final FutureProviderFamily<List<TopicProgress>, int> topicProgressProvider =
    FutureProvider.family<List<TopicProgress>, int>((ref, courseId) async {
      final topics = await ref.watch(topicsProvider(courseId).future);
      final mastery = await ref.watch(masteryProvider(courseId).future);
      final rows = <TopicProgress>[
        for (final topic in topics)
          TopicProgress(topic: topic, mastery: mastery[topic.id]),
      ]..sort(_weakestFirst);
      return rows;
    });

int _weakestFirst(TopicProgress a, TopicProgress b) {
  final left = a.mastery;
  final right = b.mastery;
  if (left == null && right == null) {
    return a.topic.id.compareTo(b.topic.id);
  }
  if (left == null) {
    return 1;
  }
  if (right == null) {
    return -1;
  }
  return left.compareTo(right);
}

/// The newest finished lecture of a course, if any.
final FutureProviderFamily<Lecture?, int> latestLectureProvider =
    FutureProvider.family<Lecture?, int>((ref, courseId) async {
      final lectures = await ref.watch(lecturesProvider(courseId).future);
      for (final lecture in lectures) {
        if (lecture.status == LectureStatus.done) {
          return lecture;
        }
      }
      return null;
    });
