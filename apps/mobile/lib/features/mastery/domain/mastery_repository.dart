import 'package:study_coach/features/mastery/domain/mastery_entities.dart';

abstract interface class MasteryRepository {
  Future<List<TopicMasteryEntity>> fetchCourseMastery(int courseId);
}
