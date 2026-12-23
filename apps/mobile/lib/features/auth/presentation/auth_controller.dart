import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/data/course_membership.dart';
import 'package:study_coach/core/data/profile_sync.dart';
import 'package:study_coach/core/offline/saved_lectures.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/state/session_expiry.dart';
import 'package:study_coach/features/auth/data/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';

/// Runs auth calls and keeps [sessionProvider] in step with the account.
class AuthController {
  const new(this._ref);

  final Ref _ref;

  AuthRepository get _repository => _ref.read(authRepositoryProvider);

  SessionController get _session => _ref.read(sessionProvider.notifier);

  /// Restores a saved session at start-up. Returns whether one was found.
  bool restore() {
    final user = _repository.currentUser;
    if (user == null) {
      return false;
    }
    _apply(user);
    unawaited(_ref.read(courseMembershipProvider).loadFromServer());
    unawaited(_ref.read(profileSyncProvider).loadFromServer());
    unawaited(_ref.read(profileSyncProvider).loadQuizHistory());
    return true;
  }

  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) {
    return _withDemoFallback(email: email, name: name, () async {
      final outcome = await _repository.signUp(
        name: name,
        email: email,
        password: password,
      );
      final user = _repository.currentUser;
      if (outcome == AuthOutcome.signedIn && user != null) {
        _apply(user, fallbackName: name);
        // Saves the sign-up name as the profile name.
        await _ref.read(profileSyncProvider).loadFromServer();
        unawaited(_ref.read(profileSyncProvider).loadQuizHistory());
      }
      return outcome;
    });
  }

  Future<AuthOutcome> signIn({
    required String email,
    required String password,
  }) {
    return _withDemoFallback(email: email, () async {
      _apply(await _repository.signIn(email: email, password: password));
      await _ref.read(courseMembershipProvider).loadFromServer();
      await _ref.read(profileSyncProvider).loadFromServer();
      unawaited(_ref.read(profileSyncProvider).loadQuizHistory());
      return AuthOutcome.signedIn;
    });
  }

  Future<void> sendPasswordReset(String email) =>
      _repository.sendPasswordReset(email);

  Future<void> resendConfirmation(String email) =>
      _repository.resendConfirmation(email);

  Future<void> signOut() async {
    try {
      await _repository.signOut();
    } on AuthFailure {
      // The local session is cleared even when the server can't be reached.
    }
    await clearOfflineData(_ref);
    _session.signOut();
    _ref.read(sessionExpiryProvider.notifier).clear();
  }

  /// DEMO MODE: with DEMO_MODE=fallback, a network failure signs the user in
  /// on this device so the review can go on. Wrong passwords still fail.
  Future<AuthOutcome> _withDemoFallback(
    Future<AuthOutcome> Function() call, {
    required String email,
    String name = '',
  }) async {
    try {
      return await call();
    } on AuthFailure catch (failure) {
      final isDemo = _ref.read(appConfigProvider).demoMode == DemoMode.fallback;
      if (!isDemo || failure.kind != AuthFailureKind.network) {
        rethrow;
      }
      _apply(AuthUser(id: 'device', email: email.trim(), name: name.trim()));
      return AuthOutcome.signedInOnDevice;
    }
  }

  void _apply(AuthUser user, {String fallbackName = ''}) {
    _ref.read(sessionExpiryProvider.notifier).clear();
    final trimmed = (user.name.isNotEmpty ? user.name : fallbackName).trim();
    final name = trimmed.isNotEmpty ? trimmed : user.email.split('@').first;
    if (_repository.isRemote && user.id != 'device') {
      _session.startAccount(name: name, email: user.email);
    } else {
      _session.signIn(name: name, email: user.email);
    }
  }
}

final authControllerProvider = Provider<AuthController>(AuthController.new);
