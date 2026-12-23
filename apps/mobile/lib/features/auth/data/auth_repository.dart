import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Sign-up, sign-in and sign-out. The app talks to Supabase Auth only for
/// accounts; all data still goes through our API with the session token.
abstract interface class AuthRepository {
  /// Whether accounts are stored on a server (false: this device only).
  bool get isRemote;

  /// The account restored from a saved session, or null.
  AuthUser? get currentUser;

  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  });

  Future<AuthUser> signIn({required String email, required String password});

  Future<void> sendPasswordReset(String email);

  /// Sends the sign-up confirmation email again.
  Future<void> resendConfirmation(String email);

  Future<void> signOut();
}

/// Real accounts in Supabase Auth. A new account also gets a `users` row
/// through the `on_auth_user_created` trigger (db/migrations/0001_init.sql).
class SupabaseAuthRepository implements AuthRepository {
  const new(this._auth);

  final sb.GoTrueClient _auth;

  @override
  bool get isRemote => true;

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : _toUser(user);
  }

  @override
  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _guard(
      () => _auth.signUp(
        email: email.trim(),
        password: password,
        data: <String, dynamic>{'full_name': name.trim()},
      ),
    );
    final user = response.user;
    // With email confirmation on, Supabase hides an existing address behind
    // a user that has no identities instead of an error.
    if (user == null || (user.identities?.isEmpty ?? false)) {
      throw const AuthFailure(AuthFailureKind.emailTaken);
    }
    return response.session == null
        ? AuthOutcome.needsEmailConfirmation
        : AuthOutcome.signedIn;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _guard(
      () => _auth.signInWithPassword(email: email.trim(), password: password),
    );
    final user = response.user;
    if (user == null) {
      throw const AuthFailure(AuthFailureKind.invalidCredentials);
    }
    return _toUser(user);
  }

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.resetPasswordForEmail(email.trim()));

  @override
  Future<void> resendConfirmation(String email) =>
      _guard(() => _auth.resend(type: sb.OtpType.signup, email: email.trim()));

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  static AuthUser _toUser(sb.User user) {
    final name = user.userMetadata?['full_name'];
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
      name: name is String ? name : '',
    );
  }

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on sb.AuthRetryableFetchException catch (error) {
      throw AuthFailure(AuthFailureKind.network, error.message);
    } on sb.AuthException catch (error) {
      throw AuthFailure(
        mapAuthError(error.code, error.statusCode),
        error.message,
      );
    } on TimeoutException {
      throw const AuthFailure(AuthFailureKind.network);
    }
  }
}

/// Maps a Supabase Auth error code to what the screens show.
AuthFailureKind mapAuthError(String? code, String? statusCode) {
  switch (code) {
    case 'invalid_credentials':
    case 'user_not_found':
      return AuthFailureKind.invalidCredentials;
    case 'user_already_exists':
    case 'email_exists':
      return AuthFailureKind.emailTaken;
    case 'email_not_confirmed':
      return AuthFailureKind.emailNotConfirmed;
    case 'weak_password':
      return AuthFailureKind.weakPassword;
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return AuthFailureKind.rateLimited;
  }
  if (statusCode == '429') {
    return AuthFailureKind.rateLimited;
  }
  return AuthFailureKind.unknown;
}

/// Accounts that live only in memory on this device. Used when the build has
/// no Supabase config, and by DEMO_MODE=offline. Nothing is saved.
class DeviceAuthRepository implements AuthRepository {
  AuthUser? _user;

  @override
  bool get isRemote => false;

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    _user = AuthUser(id: 'device', email: email.trim(), name: name.trim());
    return AuthOutcome.signedIn;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    return _user = AuthUser(id: 'device', email: email.trim(), name: '');
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> resendConfirmation(String email) async {}

  @override
  Future<void> signOut() async => _user = null;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (!config.hasSupabaseConfig || config.demoMode == DemoMode.offline) {
    return DeviceAuthRepository();
  }
  return SupabaseAuthRepository(sb.Supabase.instance.client.auth);
});
