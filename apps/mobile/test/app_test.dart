import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/core/router/home_shell_screen.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _FixedLocaleController extends LocaleController {
  _FixedLocaleController(this._initial);

  final Locale _initial;

  @override
  Locale build() => _initial;
}

void main() {
  const configuredApp = AppConfig(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://staging.studycoach.test/api/v1',
    supabaseUrl: '',
    supabaseAnonKey: '',
  );

  const emptyConfigApp = AppConfig(
    flavor: AppFlavor.dev,
    apiBaseUrl: '',
    supabaseUrl: '',
    supabaseAnonKey: '',
  );

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group(
      'StudyCoachApp Health Shell (${locale.languageCode.toUpperCase()})',
      () {
        testWidgets(
          'renders loading then happy-path state with correct directionality',
          (tester) async {
            final completer = Completer<bool>();
            final mockApi = _MockApiClient();
            when(mockApi.checkHealth).thenAnswer((_) => completer.future);

            final container = ProviderContainer(
              overrides: [
                appConfigProvider.overrideWithValue(configuredApp),
                apiClientProvider.overrideWithValue(mockApi),
                localeControllerProvider.overrideWith(
                  () => _FixedLocaleController(locale),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: const StudyCoachApp(),
              ),
            );
            await tester.pump();
            container.read(appRouterProvider).go(AppRoutes.health);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));

            final shellContext = tester.element(find.byType(HomeShellScreen));
            expect(Directionality.of(shellContext), expectedDirection);
            expect(find.byType(CircularProgressIndicator), findsOneWidget);

            completer.complete(true);
            await tester.pumpAndSettle();

            if (locale.languageCode == 'ar') {
              expect(find.text('مدرب المذاكرة الذكي'), findsOneWidget);
              expect(find.text('الخادم متصل ويعمل بنجاح'), findsOneWidget);
            } else {
              expect(find.text('AI Study Coach'), findsOneWidget);
              expect(
                find.text('Connected to server and healthy'),
                findsOneWidget,
              );
            }
          },
        );

        testWidgets('renders empty state when API_BASE_URL is unconfigured', (
          tester,
        ) async {
          final mockApi = _MockApiClient();
          final container = ProviderContainer(
            overrides: [
              appConfigProvider.overrideWithValue(emptyConfigApp),
              apiClientProvider.overrideWithValue(mockApi),
              localeControllerProvider.overrideWith(
                () => _FixedLocaleController(locale),
              ),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pump();
          container.read(appRouterProvider).go(AppRoutes.health);
          await tester.pumpAndSettle();

          verifyNever(mockApi.checkHealth);
          if (locale.languageCode == 'ar') {
            expect(find.text('لم يتم ضبط عنوان الخادم بعد.'), findsOneWidget);
          } else {
            expect(
              find.text('Server base URL is not configured yet.'),
              findsOneWidget,
            );
          }
        });

        testWidgets('renders localized error state and recovers on retry', (
          tester,
        ) async {
          final mockApi = _MockApiClient();
          var attempt = 0;
          when(mockApi.checkHealth).thenAnswer((_) async {
            attempt += 1;
            if (attempt == 1) {
              throw const ApiException(kind: ApiErrorKind.network);
            }
            return true;
          });

          final container = ProviderContainer(
            overrides: [
              appConfigProvider.overrideWithValue(configuredApp),
              apiClientProvider.overrideWithValue(mockApi),
              localeControllerProvider.overrideWith(
                () => _FixedLocaleController(locale),
              ),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pump();
          container.read(appRouterProvider).go(AppRoutes.health);
          await tester.pumpAndSettle();

          if (locale.languageCode == 'ar') {
            expect(
              find.text(
                'تعذر الاتصال بالخادم. تحقق من اتصال الإنترنت وحاول مرة أخرى.',
              ),
              findsOneWidget,
            );
            await tester.tap(find.text('إعادة المحاولة'));
          } else {
            expect(
              find.text(
                'Could not reach the server. Check your internet connection and try again.',
              ),
              findsOneWidget,
            );
            await tester.tap(find.text('Retry'));
          }

          await tester.pumpAndSettle();
          expect(attempt, 2);
          expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
        });

        testWidgets('renders localized 404 screen for unknown routes', (
          tester,
        ) async {
          final mockApi = _MockApiClient();
          final mockCourses = _MockCoursesRepository();
          when(mockApi.checkHealth).thenAnswer((_) async => true);
          when(
            mockCourses.fetchCourses,
          ).thenAnswer((_) async => const <CourseEntity>[]);

          final container = ProviderContainer(
            overrides: [
              appConfigProvider.overrideWithValue(configuredApp),
              apiClientProvider.overrideWithValue(mockApi),
              coursesRepositoryProvider.overrideWithValue(mockCourses),
              localeControllerProvider.overrideWith(
                () => _FixedLocaleController(locale),
              ),
            ],
          );
          addTearDown(container.dispose);

          container
              .read(authSessionProvider.notifier)
              .applySession(
                const AuthUser(id: 'u1', email: 'student@studycoach.test'),
              );

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pumpAndSettle();

          container.read(appRouterProvider).go('/courses/not-an-int');
          await tester.pumpAndSettle();

          if (locale.languageCode == 'ar') {
            expect(find.text('الصفحة غير موجودة'), findsOneWidget);
          } else {
            expect(find.text('Page not found'), findsOneWidget);
          }
        });
      },
    );
  }

  testWidgets('defaults to Arabic RTL and toggles dynamically to English LTR', (
    tester,
  ) async {
    final mockApi = _MockApiClient();
    when(mockApi.checkHealth).thenAnswer((_) async => true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(configuredApp),
          apiClientProvider.overrideWithValue(mockApi),
        ],
        child: const StudyCoachApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      Directionality.of(tester.element(find.byType(Scaffold))),
      TextDirection.rtl,
    );
    expect(find.text('مدرب المذاكرة الذكي'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(
      Directionality.of(tester.element(find.byType(Scaffold))),
      TextDirection.ltr,
    );
    expect(find.text('AI Study Coach'), findsOneWidget);
  });
}
