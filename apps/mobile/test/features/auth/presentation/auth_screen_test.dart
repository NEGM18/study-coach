import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _FixedLocaleController extends LocaleController {
  _FixedLocaleController(this._locale);

  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  const sampleUser = AuthUser(
    id: '12345678-1234-4234-9234-123456789abc',
    email: 'student@studycoach.test',
  );

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group('AuthScreen (${locale.languageCode.toUpperCase()})', () {
      late _MockAuthRepository authRepo;
      late _MockCoursesRepository coursesRepo;

      setUp(() {
        authRepo = _MockAuthRepository();
        coursesRepo = _MockCoursesRepository();
        when(() => authRepo.currentUser).thenReturn(null);
        when(
          () => authRepo.authStateChanges,
        ).thenAnswer((_) => const Stream<AuthUser?>.empty());
        when(
          () => coursesRepo.fetchCourses(),
        ).thenAnswer((_) async => const <CourseEntity>[]);
      });

      Widget buildSubject() {
        return ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            coursesRepositoryProvider.overrideWithValue(coursesRepo),
            localeControllerProvider.overrideWith(
              () => _FixedLocaleController(locale),
            ),
          ],
          child: const StudyCoachApp(),
        );
      }

      testWidgets(
        'validates empty email, invalid email, and short password without network calls',
        (tester) async {
          await tester.pumpWidget(buildSubject());
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(Scaffold))),
            expectedDirection,
          );

          await tester.tap(find.byKey(const Key('auth_submit_button')));
          await tester.pumpAndSettle();

          if (locale.languageCode == 'ar') {
            expect(find.text('البريد الإلكتروني مطلوب.'), findsOneWidget);
            expect(
              find.text('يجب ألا تقل كلمة المرور عن 8 أحرف.'),
              findsOneWidget,
            );
          } else {
            expect(find.text('Email address is required.'), findsOneWidget);
            expect(
              find.text('Password must be at least 8 characters.'),
              findsOneWidget,
            );
          }

          await tester.enterText(
            find.byKey(const Key('auth_email_field')),
            'not-an-email',
          );
          await tester.enterText(
            find.byKey(const Key('auth_password_field')),
            'short',
          );
          await tester.tap(find.byKey(const Key('auth_submit_button')));
          await tester.pumpAndSettle();

          if (locale.languageCode == 'ar') {
            expect(find.text('يرجى إدخال بريد إلكتروني صحيح.'), findsOneWidget);
          } else {
            expect(
              find.text('Please enter a valid email address.'),
              findsOneWidget,
            );
          }

          verifyNever(
            () => authRepo.signIn(
              email: any(named: 'email'),
              password: any(named: 'password'),
            ),
          );
        },
      );

      testWidgets('displays localized error on invalid credentials', (
        tester,
      ) async {
        when(
          () => authRepo.signIn(
            email: 'student@studycoach.test',
            password: 'wrong-password',
          ),
        ).thenThrow(const AuthFailure(AuthFailureKind.invalidCredentials));

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'student@studycoach.test',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'wrong-password',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();

        if (locale.languageCode == 'ar') {
          expect(
            find.text('بيانات الدخول غير صحيحة. تحقق من البريد وكلمة المرور.'),
            findsOneWidget,
          );
        } else {
          expect(
            find.text('Invalid credentials. Check your email and password.'),
            findsOneWidget,
          );
        }
      });

      testWidgets('signs up new student, navigates to courses, and signs out', (
        tester,
      ) async {
        when(
          () => authRepo.signUp(
            email: 'student@studycoach.test',
            password: 'strong-password',
          ),
        ).thenAnswer((_) async => sampleUser);
        when(() => authRepo.signOut()).thenAnswer((_) async {});

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        await tester.tap(
          find.text(locale.languageCode == 'ar' ? 'إنشاء حساب' : 'Sign up'),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'student@studycoach.test',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'strong-password',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();

        expect(
          find.text(
            locale.languageCode == 'ar' ? 'المقررات الدراسية' : 'Courses',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('courses_sign_out_button')));
        await tester.pumpAndSettle();

        verify(() => authRepo.signOut()).called(1);
        expect(find.byKey(const Key('auth_email_field')), findsOneWidget);
      });
    });
  }
}
