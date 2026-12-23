import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/data/course_invites.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/invites/presentation/invite_sheet.dart';
import 'package:study_coach/features/invites/presentation/join_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class _MockHttpClientAdapter extends Mock implements HttpClientAdapter;

class _FakeRequestOptions extends Fake implements RequestOptions;

const String _code = 'K7QM2XPA';
const String _expiredCode = 'OLDC0DE9';

/// Answers like the Study Coach API for one course with one invite code.
class _FakeServer {
  bool isMember = false;
  final List<String> calls = <String>[];

  ResponseBody answer(RequestOptions options) {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    calls.add('${options.method} $path');
    Object body;
    var status = 200;
    if (path == '/invites/$_code' && options.method == 'GET') {
      body = <String, Object?>{
        'invite_code': _code,
        'course_id': 3,
        'code': 'DS301',
        'name': 'Data Structures',
        'name_ar': 'هياكل البيانات',
        'is_member': isMember,
        'student_count': 38,
        'lecture_count': 7,
        'expires_at': '2026-12-30T12:00:00Z',
      };
    } else if (path.startsWith('/invites/$_expiredCode')) {
      status = 410;
      body = <String, Object?>{'detail': 'Invite expired'};
    } else if (path == '/invites/$_code/join' && options.method == 'POST') {
      isMember = true;
      body = <String, Object?>{'course_id': 3, 'role': 'student'};
    } else if (path == '/courses/3/invite') {
      body = <String, Object?>{
        'course_id': 3,
        'code': _code,
        'url': 'studycoach://app/join/$_code',
        'expires_at': '2026-12-30T12:00:00Z',
      };
    } else if (path == '/courses') {
      body = <Object?>[];
    } else {
      status = 404;
      body = <String, Object?>{'detail': 'Invite not found'};
    }
    return ResponseBody.fromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(body))),
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }
}

void main() {
  setUpAll(() => registerFallbackValue(_FakeRequestOptions()));

  late _FakeServer server;
  late ProviderContainer container;

  setUp(() {
    server = _FakeServer();
    final adapter = _MockHttpClientAdapter();
    when(() => adapter.fetch(any(), any(), any())).thenAnswer(
      (invocation) async =>
          server.answer(invocation.positionalArguments.first as RequestOptions),
    );
    container = ProviderContainer(
      overrides: [
        studyCoachApiProvider.overrideWithValue(
          StudyCoachApi(
            client: ApiClient(
              apiBaseUrl: 'http://10.0.2.2:8000',
              httpClientAdapter: adapter,
            ),
            store: DemoStore(),
            fallback: DemoFallback(
              mode: DemoMode.off,
              liveTimeout: const Duration(seconds: 1),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<GoRouter> pumpApp(
    WidgetTester tester,
    String location, {
    Locale locale = const Locale('en'),
  }) async {
    final router = GoRouter(
      initialLocation: location,
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(path: '/welcome', builder: (_, _) => const Text('welcome')),
        GoRoute(path: '/onboarding', builder: (_, _) => const Text('onboard')),
        GoRoute(path: '/join', builder: (_, _) => const JoinCodeScreen()),
        GoRoute(
          path: '/join/:code',
          builder: (_, state) =>
              JoinInviteScreen(code: state.pathParameters['code']!),
        ),
        GoRoute(
          path: '/courses/:id',
          builder: (_, state) => Text('course ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  void signIn() =>
      container.read(sessionProvider.notifier).signIn(name: 'Omar');

  testWidgets('an invite link shows the course and joins it', (tester) async {
    signIn();
    await pumpApp(tester, '/join/$_code');

    expect(find.text('Data Structures'), findsOneWidget);
    await tester.tap(find.text('Join course'));
    await tester.pumpAndSettle();

    expect(server.calls, contains('POST /invites/$_code/join'));
    expect(find.text('course 3'), findsOneWidget);
    expect(container.read(sessionProvider).selectedCourseIds, contains(3));
  });

  testWidgets('the invite shows the class size', (tester) async {
    signIn();
    await pumpApp(tester, '/join/$_code');

    expect(find.text('38 students · 7 lectures'), findsOneWidget);
  });

  testWidgets('the class size reads in Arabic', (tester) async {
    signIn();
    await pumpApp(tester, '/join/$_code', locale: const Locale('ar'));

    expect(find.text('38 طالب · 7 محاضرات'), findsOneWidget);
  });

  testWidgets('an expired invite says it ran out and offers code entry', (
    tester,
  ) async {
    signIn();
    await pumpApp(tester, '/join/$_expiredCode');

    expect(find.text('This invite expired'), findsOneWidget);
    expect(find.textContaining('Invite links work for 7 days'), findsOneWidget);
    expect(find.text('Enter a code'), findsOneWidget);
  });

  testWidgets('a lower-case link still finds the invite', (tester) async {
    signIn();
    await pumpApp(tester, '/join/${_code.toLowerCase()}');

    expect(find.text('Data Structures'), findsOneWidget);
    expect(server.calls, contains('GET /invites/$_code'));
  });

  testWidgets('shows the Arabic course name in Arabic', (tester) async {
    signIn();
    await pumpApp(tester, '/join/$_code', locale: const Locale('ar'));

    expect(find.text('هياكل البيانات'), findsOneWidget);
    expect(find.text('انضم للمادة'), findsOneWidget);
    final card = tester.element(find.text('هياكل البيانات'));
    expect(Directionality.of(card), TextDirection.rtl);
  });

  testWidgets('a member is offered the course instead of joining', (
    tester,
  ) async {
    signIn();
    server.isMember = true;
    await pumpApp(tester, '/join/$_code');

    expect(find.text("You're already in this course."), findsOneWidget);
    expect(find.text('Join course'), findsNothing);
    await tester.tap(find.text('Open course'));
    await tester.pumpAndSettle();
    expect(find.text('course 3'), findsOneWidget);
  });

  testWidgets('an unknown invite says so and offers code entry', (
    tester,
  ) async {
    signIn();
    await pumpApp(tester, '/join/ZZZZZZZZ');

    expect(
      find.text(
        "This invite doesn't work. Ask your classmate for a new link or code.",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Enter a code'));
    await tester.pumpAndSettle();
    expect(find.byType(JoinCodeScreen), findsOneWidget);
  });

  testWidgets('a signed-out student signs in first and the invite is kept', (
    tester,
  ) async {
    await pumpApp(tester, '/join/$_code');

    expect(find.text('onboard'), findsOneWidget);
    expect(container.read(pendingInviteProvider), _code);
    expect(server.calls, isEmpty);
  });

  testWidgets('typing a code or pasting a link opens the invite', (
    tester,
  ) async {
    signIn();
    await pumpApp(tester, '/join');

    await tester.enterText(find.byKey(const ValueKey('join-code-field')), 'x');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining("doesn't look like an invite code"),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('join-code-field')),
      'studycoach://app/join/k7qm-2xpa',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Data Structures'), findsOneWidget);
  });

  testWidgets('the invite sheet shows the code and link to share', (
    tester,
  ) async {
    signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: InviteSheet(
              course: Course(id: 3, code: 'DS301', name: 'Data Structures'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Invite classmates to Data Structures'), findsOneWidget);
    expect(find.text(_code), findsOneWidget);
    expect(find.text('studycoach://app/join/$_code'), findsOneWidget);
    expect(find.text('Share invite'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('invite-expires')),
      findsOneWidget,
    );
    expect(find.textContaining('This link works until Wed'), findsOneWidget);
    expect(server.calls, contains('GET /courses/3/invite'));
  });
}
