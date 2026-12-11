import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/mastery/data/api_mastery_repository.dart';
import 'package:study_coach/features/mastery/domain/mastery_entities.dart';
import 'package:study_coach/features/mastery/domain/mastery_repository.dart';

final Provider<MasteryRepository> masteryRepositoryProvider =
    Provider<MasteryRepository>((ref) {
      final apiClient = ref.watch(apiClientProvider);
      return ApiMasteryRepository(apiClient: apiClient);
    });

final FutureProviderFamily<List<TopicMasteryEntity>, int>
courseMasteryProvider = FutureProvider.family<List<TopicMasteryEntity>, int>(
  (ref, courseId) async =>
      await ref.watch(masteryRepositoryProvider).fetchCourseMastery(courseId),
  retry: (_, _) => null,
);
