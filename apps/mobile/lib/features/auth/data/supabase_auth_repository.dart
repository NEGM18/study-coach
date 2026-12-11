import 'dart:async';

import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository({required AppConfig config}) : _config = config;

  final AppConfig _config;

  sb.GoTrueClient? get _auth {
    if (!_config.hasSupabaseConfig) {
      return null;
    }
    try {
      return sb.Supabase.instance.client.auth;
    } on Object {
      return null;
    }
  }

  @override
  AuthUser? get currentUser => _mapUser(_auth?.currentUser);

  @override
  String? get currentAccessToken => _auth?.currentSession?.accessToken;

  @override
  Stream<AuthUser?> get authStateChanges {
    final auth = _auth;
    if (auth == null) {
      return const Stream<AuthUser?>.empty();
    }
    return auth.onAuthStateChange.map(
      (event) => _mapUser(event.session?.user ?? auth.currentUser),
    );
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final auth = _requireAuth();
    try {
      final response = await auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = _mapUser(response.user);
      if (user == null) {
        throw const AuthFailure(AuthFailureKind.invalidCredentials);
      }
      return user;
    } on AuthFailure {
      rethrow;
    } on sb.AuthException catch (error) {
      throw _mapAuthException(error);
    } on Object {
      throw const AuthFailure(AuthFailureKind.network);
    }
  }

  @override
  Future<AuthUser> signUp({
    required String email,
    required String password,
  }) async {
    final auth = _requireAuth();
    try {
      final response = await auth.signUp(
        email: email.trim(),
        password: password,
      );
      final user = _mapUser(response.user);
      if (user == null) {
        throw const AuthFailure(AuthFailureKind.unknown);
      }
      return user;
    } on AuthFailure {
      rethrow;
    } on sb.AuthException catch (error) {
      throw _mapAuthException(error);
    } on Object {
      throw const AuthFailure(AuthFailureKind.network);
    }
  }

  @override
  Future<void> signOut() async {
    final auth = _auth;
    if (auth == null) {
      return;
    }
    try {
      await auth.signOut();
    } on Object {
      throw const AuthFailure(AuthFailureKind.network);
    }
  }

  sb.GoTrueClient _requireAuth() {
    final auth = _auth;
    if (auth == null) {
      throw const AuthFailure(AuthFailureKind.network);
    }
    return auth;
  }

  static AuthUser? _mapUser(sb.User? user) {
    if (user == null) {
      return null;
    }
    return AuthUser(id: user.id, email: user.email ?? '');
  }

  static AuthFailure _mapAuthException(sb.AuthException error) {
    final lower = error.message.toLowerCase();
    if (lower.contains('already') || lower.contains('exists')) {
      return const AuthFailure(AuthFailureKind.emailAlreadyInUse);
    }
    if (lower.contains('invalid') || lower.contains('credentials')) {
      return const AuthFailure(AuthFailureKind.invalidCredentials);
    }
    if (lower.contains('network') || lower.contains('socket')) {
      return const AuthFailure(AuthFailureKind.network);
    }
    return const AuthFailure(AuthFailureKind.unknown);
  }
}
