import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/auth/data/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:study_coach/features/profile/data/account_repository.dart';
import 'package:study_coach/features/profile/presentation/profile_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// `DELETE /me` answered in memory with [status].
class _Backend implements HttpClientAdapter {
  new({this.status = 200});

  final int status;
  final List<String> calls = <String>[];
  Object? body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add('${options.method} ${options.uri.path}');
    body = options.data;
    return ResponseBody.fromBytes(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            status == 200
                ? <String, Object?>{'deleted': true, 'deleted_lectures': 1}
                : <String, Object?>{'detail': 'down'},
          ),
        ),
      ),
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Auth implements AuthRepository {
  int signOuts = 0;

  @override
  bool get isRemote => true;

  @override
  AuthUser? get currentUser => null;

  @override
  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async => AuthOutcome.signedIn;

  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> resendConfirmation(String email) async {}

  @override
  Future<void> signOut() async => signOuts++;
}

ProviderContainer _container(_Backend backend, _Auth auth) {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      studyCoachApiProvider.overrideWithValue(
        StudyCoachApi(
          client: ApiClient(
            apiBaseUrl: 'http://10.0.2.2:8000',
            httpClientAdapter: backend,
          ),
          fallback: DemoFallback(
            mode: DemoMode.fallback,
            liveTimeout: const Duration(seconds: 1),
          ),
          store: DemoStore(),
        ),
      ),
    ],
  );
  container
      .read(sessionProvider.notifier)
      .startAccount(name: 'Omar', email: 'student@example.com');
  return container;
}

void main() {
  test('deletes the server account, then signs out', () async {
    final backend = _Backend();
    final auth = _Auth();
    final container = _container(backend, auth);
    addTearDown(container.dispose);

    expect(
      await container.read(accountRepositoryProvider).deleteAccount(),
      isTrue,
    );
    expect(backend.calls, <String>['DELETE /api/v1/me']);
    expect(backend.body, <String, Object?>{'confirm': 'DELETE'});
    expect(auth.signOuts, 1);
    expect(container.read(sessionProvider).isSignedIn, isFalse);
  });

  test('stays signed in when the server could not delete it', () async {
    final backend = _Backend(status: 503);
    final auth = _Auth();
    final container = _container(backend, auth);
    addTearDown(container.dispose);

    expect(
      await container.read(accountRepositoryProvider).deleteAccount(),
      isFalse,
    );
    expect(auth.signOuts, 0);
    expect(container.read(sessionProvider).isSignedIn, isTrue);
  });

  testWidgets('the delete button works only after typing the word', (
    tester,
  ) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await showDialog<bool>(
              context: context,
              builder: (_) => const DeleteAccountDialog(),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final delete = find.widgetWithText(TextButton, 'امسح الحساب');
    expect(tester.widget<TextButton>(delete).onPressed, isNull);

    final field = find.byKey(const ValueKey<String>('delete-account-confirm'));
    await tester.enterText(field, 'امس');
    await tester.pump();
    expect(tester.widget<TextButton>(delete).onPressed, isNull);

    await tester.enterText(field, 'امسح');
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });
}
