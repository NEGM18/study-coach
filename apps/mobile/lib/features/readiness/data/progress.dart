import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/readiness/domain/models.dart';

final FutureProviderFamily<Map<int, double>, int> masteryProvider =
    FutureProvider.autoDispose.family<Map<int, double>, int>((ref, id) async {
      final rows = await ref
          .watch(apiClientProvider)
          .list('/mastery', Mastery.fromJson, query: {'course_id': id});
      return {for (final row in rows) row.topicId: row.mastery};
    });

// Use value equality for the family key, and repeated query fields for FastAPI.
typedef Exam = ({int course, String ids});
final FutureProviderFamily<Readiness, Exam> readinessProvider = FutureProvider
    .autoDispose
    .family<Readiness, Exam>(
      (ref, exam) async => Readiness.fromJson(
        await ref
            .watch(apiClientProvider)
            .getJson(
              '/courses/${exam.course}/readiness',
              query: {'topic_ids': exam.ids.split(',')},
            ),
      ),
    );
