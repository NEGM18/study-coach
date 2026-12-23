import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/notifications/data/notifications_repository.dart';

export 'package:study_coach/features/notifications/domain/app_notice.dart';

void _warn(String message) =>
    developer.log(message, name: 'study_coach.notices', level: 900);

/// The student's notices and unread count.
///
/// With a real account they come from the server (`GET /notifications`),
/// which writes them when a lecture is processed, a quiz changes the plan or
/// an exam is near. Without one (before sign-in, local or demo sign-in) the
/// list is the SIMULATED sample from the demo store.
class NotificationsController extends AsyncNotifier<NoticeFeed> {
  @override
  Future<NoticeFeed> build() {
    // A new account (or signing out) loads the right list.
    ref.watch(
      sessionProvider.select((s) => (s.isSignedIn, s.hasServerAccount)),
    );
    return _load();
  }

  bool get _hasAccount => ref.read(sessionProvider).hasServerAccount;

  Future<NoticeFeed> _load() async {
    if (!_hasAccount) {
      return NoticeFeed.fromJson(ref.read(demoStoreProvider).notifications());
    }
    return await ref.read(notificationsRepositoryProvider).fetch();
  }

  /// Fetches the list again. Keeps the last list, and returns null, when the
  /// server can't be reached.
  Future<NoticeFeed?> reload() async {
    try {
      final feed = await _load();
      state = AsyncData<NoticeFeed>(feed);
      return feed;
    } on Object catch (error, stack) {
      _warn('Could not load notifications: $error');
      if (!state.hasValue) {
        state = AsyncError<NoticeFeed>(error, stack);
      }
      return null;
    }
  }

  /// The student opened [notice]: it is read from now on.
  Future<void> open(AppNotice notice) async {
    final current = state.value;
    if (notice.isRead || current == null) {
      return;
    }
    state = AsyncData<NoticeFeed>(current.markRead(notice.id));
    await _saveRead(<int>[notice.id]);
  }

  /// Marks every notice read. Returns false when the server refused.
  Future<bool> markAllRead() async {
    final current = state.value;
    if (current == null) {
      return true;
    }
    state = AsyncData<NoticeFeed>(current.markAllRead());
    return await _saveRead(null);
  }

  Future<bool> _saveRead(List<int>? ids) async {
    if (!_hasAccount) {
      ref.read(demoStoreProvider).markNoticesRead(ids);
      return true;
    }
    try {
      final unread = await ref
          .read(notificationsRepositoryProvider)
          .markRead(ids);
      final current = state.value;
      if (current != null) {
        state = AsyncData<NoticeFeed>(
          NoticeFeed(
            items: current.items,
            unreadCount: unread,
            isAvailable: current.isAvailable,
          ),
        );
      }
      return true;
    } on Object catch (error) {
      _warn('Could not mark notifications read: $error');
      return false;
    }
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsController, NoticeFeed>(
      NotificationsController.new,
    );

/// The badge on the chat header and the drawer.
final unreadNoticeCountProvider = Provider<int>(
  (ref) => ref.watch(notificationsProvider).value?.unreadCount ?? 0,
);
