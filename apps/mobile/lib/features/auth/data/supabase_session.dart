import 'dart:async';
import 'dart:io';

import 'package:study_coach/features/auth/domain/session.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class SupabaseSession extends Session {
  new(this._auth) {
    _events = _auth.onAuthStateChange.listen(
      (_) => notifyListeners(),
      onError: (Object _) => notifyListeners(),
    );
  }
  final sb.GoTrueClient _auth;
  late final StreamSubscription<sb.AuthState> _events;
  @override
  String? get userId => _auth.currentUser?.id;
  @override
  String? get name => _auth.currentUser?.userMetadata?['name'] as String?;
  String? get token => _auth.currentSession?.accessToken;

  Future<void> _authenticate(Future<sb.AuthResponse> Function() call) async {
    try {
      await call();
    } on SocketException {
      throw AuthProblem.offline;
    } on sb.AuthRetryableFetchException {
      throw AuthProblem.offline;
    } on sb.AuthException catch (e) {
      throw switch (e.code) {
        'invalid_credentials' => AuthProblem.invalid,
        'email_not_confirmed' => AuthProblem.unconfirmed,
        'email_exists' || 'user_already_exists' => AuthProblem.taken,
        'weak_password' => AuthProblem.weak,
        'over_request_rate_limit' ||
        'over_email_send_rate_limit' => AuthProblem.slowDown,
        _ => AuthProblem.failed,
      };
    }
  }

  @override
  Future<void> register(String name, String email, String password) =>
      _authenticate(
        () => _auth.signUp(
          email: email,
          password: password,
          data: {'name': name},
        ),
      );
  @override
  Future<void> signIn(String email, String password) => _authenticate(
    () => _auth.signInWithPassword(email: email, password: password),
  );
  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on Exception {
      if (userId != null) rethrow;
    }
  }

  @override
  void dispose() {
    unawaited(_events.cancel());
    super.dispose();
  }
}
