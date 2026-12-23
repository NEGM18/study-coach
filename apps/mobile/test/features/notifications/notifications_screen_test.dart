import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';
import 'package:study_coach/features/notifications/presentation/notifications_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

Widget _app(ProviderContainer container) {
  final router = GoRouter(
    initialLocation: '/notifications',
    routes: <RouteBase>[
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/lectures/:id',
        builder: (context, state) =>
            Text('lecture ${state.pathParameters['id']}'),
      ),
      GoRoute(path: '/plan', builder: (context, state) => const Text('plan')),
      GoRoute(
        path: '/progress',
        builder: (context, state) => const Text('progress'),
      ),
    ],
  );
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
    ),
  );
}

void main() {
  ProviderContainer make() {
    final container = ProviderContainer(
      overrides: [
        coursesProvider.overrideWith((ref) async => const <Course>[]),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  testWidgets('before sign-in it shows the sample notices, unread first', (
    tester,
  ) async {
    final container = make();
    await tester.pumpWidget(_app(container));
    await tester.pumpAndSettle();

    expect(find.text('“Lecture 3: Binary Search Trees” is ready'), findsOne);
    expect(find.text('Plan updated'), findsOne);
    expect(find.byKey(const ValueKey<String>('unread-dot')), findsNWidgets(2));
    expect(container.read(unreadNoticeCountProvider), 2);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('unread-dot')), findsNothing);
    expect(container.read(unreadNoticeCountProvider), 0);
  });

  testWidgets('opening a notice marks it read and opens its lecture', (
    tester,
  ) async {
    final container = make();
    await tester.pumpWidget(_app(container));
    await tester.pumpAndSettle();

    await tester.tap(find.text('“Lecture 3: Binary Search Trees” is ready'));
    await tester.pumpAndSettle();
    expect(find.text('lecture 101'), findsOne);
    expect(container.read(unreadNoticeCountProvider), 1);
  });

  testWidgets('an empty list says what will show up', (tester) async {
    final container = ProviderContainer(
      overrides: [
        coursesProvider.overrideWith((ref) async => const <Course>[]),
        notificationsProvider.overrideWith(_EmptyController.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(_app(container));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOne);
  });
}

class _EmptyController extends NotificationsController {
  @override
  Future<NoticeFeed> build() async => NoticeFeed.empty;
}
