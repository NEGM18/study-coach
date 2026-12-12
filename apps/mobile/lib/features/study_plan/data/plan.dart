import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/study_plan/domain/models.dart';

final FutureProviderFamily<List<Activity>, int> planProvider = FutureProvider
    .autoDispose
    .family<List<Activity>, int>((ref, id) async {
      final rows = await ref
          .watch(apiClientProvider)
          .list('/study-plan', Activity.fromJson, query: {'course_id': id});
      return rows..sort((a, b) => a.position.compareTo(b.position));
    });
