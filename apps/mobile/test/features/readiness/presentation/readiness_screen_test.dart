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
import 'package:study_coach/features/readiness/data/readiness_models.dart';
import 'package:study_coach/features/readiness/domain/readiness_entities.dart';
import 'package:study_coach/features/readiness/domain/readiness_repository.dart';
import 'package:study_coach/features/readiness/presentation/readiness_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _MockReadinessRepository extends Mock implements ReadinessRepository {}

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
  ];

  group('ExamReadinessDto snake_case JSON contract', () {
    test('parses assessed and unassessed (null score) payloads', () {
      final assessed = ExamReadinessDto.fromJson(<String, dynamic>{
        'score': 0.625,
        'coverage': 0.666,
        'assessed_topic_count': 2,
        'topic_count': 3,
      }).toEntity();

      final unassessed = ExamReadinessDto.fromJson(<String, dynamic>{
        'score': null,
        'coverage': 0.0,
        'assessed_topic_count': 0,
        'topic_count': 2,
      }).toEntity();

      expect(assessed.scorePercent, 63);
      expect(assessed.coveragePercent, 67);
      expect(unassessed.score, isNull);
      expect(unassessed.scorePercent, isNull);
    });
  });

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group('ReadinessScreen (${locale.languageCode.toUpperCase()})', () {
      late _MockAuthRepository authRepo;
      late _MockCoursesRepository coursesRepo;
      late _MockReadinessRepository readinessRepo;

      setUp(() {
        authRepo = _MockAuthRepository();
        coursesRepo = _MockCoursesRepository();
        readinessRepo = _MockReadinessRepository();
        when(() => authRepo.currentUser).thenReturn(signedInUser);
        when(
          () => authRepo.authStateChanges,
        ).thenAnswer((_) => const Stream<AuthUser?>.empty());
        when(
          () => coursesRepo.fetchCourses(),
        ).thenAnswer((_) async => const <CourseEntity>[]);
      });

      ProviderContainer createContainer() {
        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            coursesRepositoryProvider.overrideWithValue(coursesRepo),
            readinessRepositoryProvider.overrideWithValue(readinessRepo),
            localeControllerProvider.overrideWith(
              () => _FixedLocaleController(locale),
            ),
          ],
        );
        addTearDown(container.dispose);
        return container;
      }

      testWidgets('renders empty state when course has no syllabus topics', (
        tester,
      ) async {
        when(
          () => coursesRepo.fetchTopics(2),
        ).thenAnswer((_) async => const <CourseTopicEntity>[]);

        final container = createContainer();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const StudyCoachApp(),
          ),
        );
        await tester.pumpAndSettle();

        container.read(appRouterProvider).go('/courses/2/readiness');
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(Scaffold))),
          expectedDirection,
        );
        expect(
          find.text(
            locale.languageCode == 'ar'
                ? 'لا توجد موضوعات متاحة لحساب الاستعداد في هذا المقرر.'
                : 'No syllabus topics available to calculate readiness for this course.',
          ),
          findsOneWidget,
        );
      });

      testWidgets(
        'renders error with retry, unassessed null score, and interactive topic filter score',
        (tester) async {
          when(
            () => coursesRepo.fetchTopics(2),
          ).thenAnswer((_) async => topics);

          var fullScopeCalls = 0;
          when(
            () => readinessRepo.fetchExamReadiness(
              courseId: 2,
              topicIds: <int>[201, 204],
            ),
          ).thenAnswer((_) async {
            fullScopeCalls += 1;
            if (fullScopeCalls == 1) {
              throw const ApiException(kind: ApiErrorKind.network);
            }
            return const ExamReadinessEntity(
              score: null,
              coverage: 0,
              assessedTopicCount: 0,
              topicCount: 2,
            );
          });

          when(
            () => readinessRepo.fetchExamReadiness(
              courseId: 2,
              topicIds: <int>[204],
            ),
          ).thenAnswer(
            (_) async => const ExamReadinessEntity(
              score: 0.82,
              coverage: 1,
              assessedTopicCount: 1,
              topicCount: 1,
            ),
          );

          final container = createContainer();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pumpAndSettle();

          container.read(appRouterProvider).go('/courses/2/readiness');
          await tester.pumpAndSettle();

          // First call fails -> tap Retry -> shows unassessed null score state
          await tester.tap(
            find.text(locale.languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('readiness_unassessed_value')),
            findsOneWidget,
          );

          // Deselect topic 201 -> queries [204] -> displays 82% readiness!
          await tester.tap(find.byKey(const Key('readiness_topic_chip_201')));
          await tester.pumpAndSettle();

          expect(find.text('82%'), findsOneWidget);
        },
      );
    });
  }
}
