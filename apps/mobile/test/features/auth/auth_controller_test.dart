import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/auth/data/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';

/// A repository that answers from memory or fails the way it is told to.
class _FakeAuthRepository implements AuthRepository {
  AuthUser? user;
  AuthFailure? failure;
  AuthOutcome signUpOutcome = AuthOutcome.signedIn;

  @override
  bool get isRemote => true;

  @override
  AuthUser? get currentUser => user;

  @override
  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    if (failure != null) {
      throw failure!;
    }
    if (signUpOutcome == AuthOutcome.signedIn) {
      user = AuthUser(id: 'u1', email: email, name: name);
    }
    return signUpOutcome;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    if (failure != null) {
      throw failure!;
    }
    return user = AuthUser(id: 'u1', email: email, name: '');
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  final resent = <String>[];

  @override
  Future<void> resendConfirmation(String email) async => resent.add(email);

  @override
  Future<void> signOut() async => user = null;
}

AppConfig _config(DemoMode mode) => AppConfig(
  flavor: 'test',
  apiBaseUrl: '',
  supabaseUrl: 'https://example.supabase.co',
  supabaseAnonKey: 'anon',
  demoMode: mode,
);

ProviderContainer _container(
  _FakeAuthRepository repository, {
  DemoMode mode = DemoMode.off,
}) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(_config(mode)),
      authRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('sign-up stores the name and signs the session in', () async {
    final repository = _FakeAuthRepository();
    final container = _container(repository);

    final outcome = await container
        .read(authControllerProvider)
        .signUp(
          name: ' Mona ',
          email: 'mona@example.com',
          password: 'pass1234',
        );

    expect(outcome, AuthOutcome.signedIn);
    final session = container.read(sessionProvider);
    expect(session.isSignedIn, isTrue);
    expect(session.userName, 'Mona');
    expect(session.email, 'mona@example.com');
  });

  test('sign-up that needs email confirmation does not sign in', () async {
    final repository = _FakeAuthRepository()
      ..signUpOutcome = AuthOutcome.needsEmailConfirmation;
    final container = _container(repository);

    final outcome = await container
        .read(authControllerProvider)
        .signUp(name: 'Mona', email: 'mona@example.com', password: 'pass1234');

    expect(outcome, AuthOutcome.needsEmailConfirmation);
    expect(container.read(sessionProvider).isSignedIn, isFalse);
  });

  test('sign-in without a stored name uses the email name', () async {
    final container = _container(_FakeAuthRepository());

    await container
        .read(authControllerProvider)
        .signIn(email: 'ali@example.com', password: 'pass1234');

    expect(container.read(sessionProvider).userName, 'ali');
  });

  test('wrong password surfaces the failure and stays signed out', () async {
    final repository = _FakeAuthRepository()
      ..failure = const AuthFailure(AuthFailureKind.invalidCredentials);
    final container = _container(repository, mode: DemoMode.fallback);

    await expectLater(
      container
          .read(authControllerProvider)
          .signIn(email: 'ali@example.com', password: 'wrong123'),
      throwsA(isA<AuthFailure>()),
    );
    expect(container.read(sessionProvider).isSignedIn, isFalse);
  });

  test(
    'network failure falls back to the device only in demo fallback',
    () async {
      final repository = _FakeAuthRepository()
        ..failure = const AuthFailure(AuthFailureKind.network);

      final demo = _container(repository, mode: DemoMode.fallback);
      final outcome = await demo
          .read(authControllerProvider)
          .signIn(email: 'ali@example.com', password: 'pass1234');
      expect(outcome, AuthOutcome.signedInOnDevice);
      expect(demo.read(sessionProvider).isSignedIn, isTrue);

      final live = _container(repository);
      await expectLater(
        live
            .read(authControllerProvider)
            .signIn(email: 'ali@example.com', password: 'pass1234'),
        throwsA(isA<AuthFailure>()),
      );
    },
  );

  test('restore signs back in from a saved session', () {
    final repository = _FakeAuthRepository()
      ..user = const AuthUser(id: 'u1', email: 'a@b.co', name: 'Aya');
    final container = _container(repository);

    expect(container.read(authControllerProvider).restore(), isTrue);
    expect(container.read(sessionProvider).userName, 'Aya');
  });

  test('sign-out clears the session', () async {
    final repository = _FakeAuthRepository();
    final container = _container(repository);
    final auth = container.read(authControllerProvider);
    await auth.signIn(email: 'a@b.co', password: 'pass1234');

    await auth.signOut();

    expect(container.read(sessionProvider).isSignedIn, isFalse);
    expect(repository.user, isNull);
  });

  test('Supabase error codes map to messages the screens show', () {
    expect(
      mapAuthError('invalid_credentials', '400'),
      AuthFailureKind.invalidCredentials,
    );
    expect(
      mapAuthError('user_already_exists', '422'),
      AuthFailureKind.emailTaken,
    );
    expect(
      mapAuthError('email_not_confirmed', '400'),
      AuthFailureKind.emailNotConfirmed,
    );
    expect(mapAuthError('weak_password', '422'), AuthFailureKind.weakPassword);
    expect(mapAuthError(null, '429'), AuthFailureKind.rateLimited);
    expect(mapAuthError('something_new', '500'), AuthFailureKind.unknown);
  });
}
