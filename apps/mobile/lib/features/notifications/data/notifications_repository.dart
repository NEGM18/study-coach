import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/notifications/domain/app_notice.dart';

export 'package:study_coach/features/notifications/domain/app_notice.dart';

/// Reads the student's notices and marks them read through
/// [StudyCoachApi]. The server writes them (migration 0016).
class NotificationsRepository {
  const new(this._api);

  final StudyCoachApi _api;

  Future<NoticeFeed> fetch() async =>
      NoticeFeed.fromJson(await _api.getNotifications());

  /// Marks [ids], or every notice when null; returns the unread count.
  Future<int> markRead([List<int>? ids]) async {
    final json = await _api.markNotificationsRead(ids);
    return (json['unread_count'] as num?)?.toInt() ?? 0;
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(studyCoachApiProvider)),
);
