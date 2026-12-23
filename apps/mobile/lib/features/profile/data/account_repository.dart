import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';

/// Deletes the student's account: on the server when they have one, then
/// signs out on this device.
class AccountRepository {
  const new(this._ref);

  final Ref _ref;

  /// True once the account is gone and the student is signed out. False when
  /// the server could not delete it; the student stays signed in so they can
  /// try again.
  Future<bool> deleteAccount() async {
    if (_ref.read(sessionProvider).hasServerAccount) {
      try {
        await _ref.read(studyCoachApiProvider).deleteAccount();
      } on Object {
        return false;
      }
    }
    await _ref.read(authControllerProvider).signOut();
    return true;
  }
}

final accountRepositoryProvider = Provider<AccountRepository>(
  AccountRepository.new,
);
