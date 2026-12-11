import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';

abstract interface class StudyPlanRepository {
  Future<List<StudyPlanActivityEntity>> fetchStudyPlan(int courseId);
}
