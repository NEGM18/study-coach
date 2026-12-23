import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

/// Tries to get a fresh token for the signed-in account. True when it worked.
typedef SessionRefresher = Future<bool> Function();

Future<bool> _refreshSupabaseSession() async {
  try {
    final response = await Supabase.instance.client.auth.refreshSession();
    return response.session != null;
  } on Object {
    return false;
  }
}

final sessionRefresherProvider = Provider<SessionRefresher>(
  (ref) => _refreshSupabaseSession,
);

/// Whether the signed-in account's session has ended on the server: the API
/// answered 401 and a fresh token could not be had (the refresh token
/// expired, or the account was signed out elsewhere). The app then shows the
/// session-expired screen instead of failing call after call.
class SessionExpiry extends Notifier<bool> {
  bool _isChecking = false;

  @override
  bool build() => false;

  /// Called on a 401 from our API. Only a server account can expire; a
  /// device-only or demo sign-in has no server session to lose. A token that
  /// was only out of date is refreshed instead, so the next call works.
  Future<void> expire() async {
    if (state || _isChecking || !ref.read(sessionProvider).hasServerAccount) {
      return;
    }
    _isChecking = true;
    try {
      if (!await ref.read(sessionRefresherProvider)()) {
        state = true;
      }
    } finally {
      _isChecking = false;
    }
  }

  /// After the student signs in again (or out).
  void clear() => state = false;
}

final sessionExpiryProvider = NotifierProvider<SessionExpiry, bool>(
  SessionExpiry.new,
);
