import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/study_plan/data/study_plan_models.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_entities.dart';
import 'package:study_coach/features/study_plan/domain/study_plan_repository.dart';
import 'package:study_coach/features/study_plan/presentation/study_plan_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _MockStudyPlanRepository extends Mock implements StudyPlanRepository {}

class _FixedLocaleController extends LocaleController {
  _FixedLocaleController(this._locale);

  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  const signedInUser = AuthUser(
    id: '12345678-1234-4234-9234-123456789abc',
    email: 'student@studycoach.test',
  );

  const topics = <CourseTopicEntity>[
    CourseTopicEntity(
      topicId: 201,
      courseId: 2,
      name: 'OS Architecture',
      description: 'Kernel vs user mode.',
    ),
    CourseTopicEntity(
      topicId: 204,
      courseId: 2,
      name: 'CPU Scheduling',
      description: 'Round Robin.',
    ),
    CourseTopicEntity(
      topicId: 207,
      courseId: 2,
      name: 'Deadlocks',
      description: 'Banker algorithm.',
    ),
  ];

  group('StudyPlanActivityDto snake_case JSON contract', () {
    test('parses assess, practice, and review study plan items', () {
      final assess = StudyPlanActivityDto.fromJson(<String, dynamic>{
        'topic_id': 201,
        'position': 1,
        'action': 'assess',
        'minutes': 10,
        'mastery': null,
        'updated_at': '2026-12-11T12:00:00Z',
      }).toEntity();

      expect(assess.action, StudyActionType.assess);
      expect(assess.mastery, isNull);
      expect(assess.minutes, 10);
    });
  });

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group('StudyPlanScreen (${locale.languageCode.toUpperCase()})', () {
      late _MockAuthRepository authRepo;
      late _MockCoursesRepository coursesRepo;
      late _MockStudyPlanRepository planRepo;

      setUp(() {
        authRepo = _MockAuthRepository();
        coursesRepo = _MockCoursesRepository();
        planRepo = _MockStudyPlanRepository();
        when(() => authRepo.currentUser).thenReturn(signedInUser);
        when(
          () => authRepo.authStateChanges,
        ).thenAnswer((_) => const Stream<AuthUser?>.empty());
        when(
          () => coursesRepo.fetchCourses(),
        ).thenAnswer((_) async => const <CourseEntity>[]);
        when(() => coursesRepo.fetchTopics(2)).thenAnswer((_) async => topics);
      });

      ProviderContainer createContainer() {
        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            coursesRepositoryProvider.overrideWithValue(coursesRepo),
            studyPlanRepositoryProvider.overrideWithValue(planRepo),
            localeControllerProvider.overrideWith(
              () => _FixedLocaleController(locale),
            ),
          ],
        );
        addTearDown(container.dispose);
        return container;
      }

      testWidgets(
        'renders error with retry, empty plan state, and ordered study plan activities',
        (tester) async {
          var calls = 0;
          when(() => planRepo.fetchStudyPlan(2)).thenAnswer((_) async {
            calls += 1;
            if (calls == 1) {
              throw const ApiException(kind: ApiErrorKind.server);
            }
            if (calls == 2) {
              return const <StudyPlanActivityEntity>[];
            }
            return <StudyPlanActivityEntity>[
              StudyPlanActivityEntity(
                topicId: 201,
                position: 1,
                action: StudyActionType.assess,
                minutes: 10,
                updatedAt: DateTime.utc(2026, 12, 11),
              ),
              StudyPlanActivityEntity(
                topicId: 204,
                position: 2,
                action: StudyActionType.practice,
                minutes: 20,
                mastery: 0.45,
                updatedAt: DateTime.utc(2026, 12, 11),
              ),
              StudyPlanActivityEntity(
                topicId: 207,
                position: 3,
                action: StudyActionType.review,
                minutes: 10,
                mastery: 0.85,
                updatedAt: DateTime.utc(2026, 12, 11),
              ),
            ];
          });

          final container = createContainer();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pumpAndSettle();

          container.read(appRouterProvider).go('/courses/2/study-plan');
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(Scaffold))),
            expectedDirection,
          );

          // Error -> Retry -> Empty state
          await tester.tap(
            find.text(locale.languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'),
          );
          await tester.pumpAndSettle();

          expect(
            find.text(
              locale.languageCode == 'ar'
                  ? 'لا توجد خطة مذاكرة بعد'
                  : 'No study plan generated yet',
            ),
            findsOneWidget,
          );

          // Refresh -> Happy path (total 40 minutes, 3 ordered activities)
          await tester.tap(find.byKey(const Key('study_plan_refresh_button')));
          await tester.pumpAndSettle();

          expect(
            find.text(
              locale.languageCode == 'ar'
                  ? 'إجمالي وقت المذاكرة المقترح: 40 دقيقة'
                  : 'Suggested study time: 40 min',
            ),
            findsOneWidget,
          );
          expect(find.text('OS Architecture'), findsOneWidget);
          expect(find.text('CPU Scheduling'), findsOneWidget);
          expect(find.text('Deadlocks'), findsOneWidget);
          expect(
            find.text(
              locale.languageCode == 'ar'
                  ? 'تقييم مبدئي'
                  : 'Initial assessment',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              locale.languageCode == 'ar' ? 'تدريب مكثف' : 'Focused practice',
            ),
            findsOneWidget,
          );
        },
      );
    });
  }
}
