import 'package:study_coach/features/auth/domain/auth_user.dart';

abstract interface class AuthRepository {
  AuthUser? get currentUser;

  String? get currentAccessToken;

  Stream<AuthUser?> get authStateChanges;

  Future<AuthUser> signIn({required String email, required String password});

  Future<AuthUser> signUp({required String email, required String password});

  Future<void> signOut();
}
