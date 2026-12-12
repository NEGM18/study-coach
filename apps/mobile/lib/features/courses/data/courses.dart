import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/courses/domain/models.dart';

final FutureProvider<List<Course>> coursesProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(apiClientProvider).list('/courses', Course.fromJson),
);
final FutureProviderFamily<List<Topic>, int> topicsProvider = FutureProvider
    .autoDispose
    .family<List<Topic>, int>(
      (ref, id) => ref
          .watch(apiClientProvider)
          .list('/courses/$id/topics', Topic.fromJson),
    );
