import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/study_plan/data/api_study_plan_repository.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_repository.dart';

final Provider<StudyPlanRepository> studyPlanRepositoryProvider =
    Provider<StudyPlanRepository>((ref) {
      final apiClient = ref.watch(apiClientProvider);
      return ApiStudyPlanRepository(apiClient: apiClient);
    });

final FutureProviderFamily<List<StudyPlanActivityEntity>, int>
courseStudyPlanProvider =
    FutureProvider.family<List<StudyPlanActivityEntity>, int>(
      (ref, courseId) async =>
          await ref.watch(studyPlanRepositoryProvider).fetchStudyPlan(courseId),
      retry: (_, _) => null,
    );
