import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/lectures/domain/models.dart';

final FutureProviderFamily<List<Lecture>, int> lecturesProvider = FutureProvider
    .autoDispose
    .family<List<Lecture>, int>(
      (ref, id) => ref
          .watch(apiClientProvider)
          .list('/lectures', Lecture.fromJson, query: {'course_id': id}),
    );

final Provider<Duration> pollIntervalProvider = Provider(
  (ref) => const Duration(seconds: 3),
);

final StreamProviderFamily<Lecture, int> lectureProvider = StreamProvider
    .autoDispose
    .family<Lecture, int>((ref, id) async* {
      final api = ref.watch(apiClientProvider);
      final delay = ref.watch(pollIntervalProvider);
      while (ref.mounted) {
        final lecture = Lecture.fromJson(await api.getJson('/lectures/$id'));
        yield lecture;
        if (lecture.status == 'done' || lecture.status == 'failed') return;
        await Future<void>.delayed(delay);
      }
    });

final FutureProviderFamily<List<Excerpt>, int> excerptsProvider = FutureProvider
    .autoDispose
    .family<List<Excerpt>, int>(
      (ref, id) => ref
          .watch(apiClientProvider)
          .list('/lectures/$id/chunks', Excerpt.fromJson),
    );

final FutureProviderFamily<Summary?, int> summaryProvider = FutureProvider
    .autoDispose
    .family<Summary?, int>((ref, id) async {
      try {
        return Summary.fromJson(
          await ref.watch(apiClientProvider).getJson('/lectures/$id/summary'),
        );
      } on ApiException catch (e) {
        if (e.statusCode == 404) return null;
        rethrow;
      }
    });
