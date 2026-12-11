import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/features/auth/data/supabase_auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>((ref) {
      final config = ref.watch(appConfigProvider);
      return SupabaseAuthRepository(config: config);
    });

class AuthSessionNotifier extends Notifier<AuthUser?> {
  StreamSubscription<AuthUser?>? _subscription;

  @override
  AuthUser? build() {
    final repository = ref.watch(authRepositoryProvider);
    unawaited(_subscription?.cancel());
    _subscription = repository.authStateChanges.listen((user) {
      state = user;
    });
    ref.onDispose(() {
      unawaited(_subscription?.cancel());
    });
    return repository.currentUser;
  }

  void applySession(AuthUser? user) {
    if (state != user) {
      state = user;
    }
  }
}

final NotifierProvider<AuthSessionNotifier, AuthUser?> authSessionProvider =
    NotifierProvider<AuthSessionNotifier, AuthUser?>(AuthSessionNotifier.new);

class AuthActionController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> signIn({required String email, required String password}) async {
    state = const AsyncLoading<void>();
    final repository = ref.read(authRepositoryProvider);
    final result = await AsyncValue.guard<AuthUser>(
      () => repository.signIn(email: email, password: password),
    );
    if (result.hasError) {
      state = AsyncError<void>(result.error!, result.stackTrace!);
      return false;
    }
    ref.read(authSessionProvider.notifier).applySession(result.requireValue);
    state = const AsyncData<void>(null);
    return true;
  }

  Future<bool> signUp({required String email, required String password}) async {
    state = const AsyncLoading<void>();
    final repository = ref.read(authRepositoryProvider);
    final result = await AsyncValue.guard<AuthUser>(
      () => repository.signUp(email: email, password: password),
    );
    if (result.hasError) {
      state = AsyncError<void>(result.error!, result.stackTrace!);
      return false;
    }
    ref.read(authSessionProvider.notifier).applySession(result.requireValue);
    state = const AsyncData<void>(null);
    return true;
  }

  Future<void> signOut() async {
    state = const AsyncLoading<void>();
    final repository = ref.read(authRepositoryProvider);
    final result = await AsyncValue.guard<void>(repository.signOut);
    if (result.hasError) {
      state = AsyncError<void>(result.error!, result.stackTrace!);
      return;
    }
    ref.read(authSessionProvider.notifier).applySession(null);
    state = const AsyncData<void>(null);
  }
}

final AsyncNotifierProvider<AuthActionController, void>
authActionControllerProvider =
    AsyncNotifierProvider<AuthActionController, void>(
      AuthActionController.new,
      retry: (_, _) => null,
    );
