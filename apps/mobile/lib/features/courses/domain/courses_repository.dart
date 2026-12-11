import 'package:study_coach/features/courses/domain/course_entities.dart';

abstract interface class CoursesRepository {
  Future<List<CourseEntity>> fetchCourses();

  Future<List<CourseTopicEntity>> fetchTopics(int courseId);

  Future<void> joinCourse(int courseId);
}
