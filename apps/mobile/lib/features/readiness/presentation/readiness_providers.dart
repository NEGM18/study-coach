import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/readiness/data/api_readiness_repository.dart';
import 'package:study_coach/features/readiness/domain/readiness_entities.dart';
import 'package:study_coach/features/readiness/domain/readiness_repository.dart';

final Provider<ReadinessRepository> readinessRepositoryProvider =
    Provider<ReadinessRepository>((ref) {
      final apiClient = ref.watch(apiClientProvider);
      return ApiReadinessRepository(apiClient: apiClient);
    });

final FutureProviderFamily<ExamReadinessEntity, ReadinessQuery>
examReadinessProvider =
    FutureProvider.family<ExamReadinessEntity, ReadinessQuery>(
      (ref, query) async => await ref
          .watch(readinessRepositoryProvider)
          .fetchExamReadiness(
            courseId: query.courseId,
            topicIds: query.topicIds,
          ),
      retry: (_, _) => null,
    );
