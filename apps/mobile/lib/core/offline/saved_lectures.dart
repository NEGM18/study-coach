import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/offline/offline_cache.dart';
import 'package:study_coach/core/offline/offline_sync.dart';
import 'package:study_coach/core/offline/outbox.dart';

/// Lectures whose summary is saved on the phone, newest first: what still
/// opens without a connection.
final FutureProvider<List<Lecture>> savedLecturesProvider =
    FutureProvider.autoDispose<List<Lecture>>((ref) async {
      final cache = ref.watch(offlineCacheProvider);
      final lectures = <Lecture>[];
      for (final key in await cache.keys('summary:')) {
        final id = int.tryParse(key.substring('summary:'.length));
        if (id == null) {
          continue;
        }
        final row = await cache.read('lecture:$id');
        if (row is Map) {
          lectures.add(Lecture.fromJson(Map<String, Object?>.from(row)));
        }
      }
      lectures.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return lectures;
    });

/// On sign-out: what was saved for one student is not left for the next.
Future<void> clearOfflineData(Ref ref) async {
  try {
    await ref.read(offlineCacheProvider).clear();
    final outbox = ref.read(outboxStoreProvider);
    await outbox.save(quizAttemptsBox, const <Map<String, Object?>>[]);
    await outbox.save(chatHistoryBox, const <Map<String, Object?>>[]);
  } on Object catch (error) {
    developer.log('Offline data not cleared: $error', name: 'offline');
  }
}
