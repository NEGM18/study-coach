import 'dart:async';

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
import 'package:study_coach/features/mastery/data/mastery_models.dart';
import 'package:study_coach/features/mastery/domain/mastery_entities.dart';
import 'package:study_coach/features/mastery/domain/mastery_repository.dart';
import 'package:study_coach/features/mastery/presentation/mastery_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _MockMasteryRepository extends Mock implements MasteryRepository {}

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

  group('MasteryDto snake_case JSON contract', () {
    test('parses snake_case fields from /api/v1/mastery', () {
      final entity = MasteryDto.fromJson(<String, dynamic>{
        'topic_id': 204,
        'mastery': 0.666,
        'updated_at': '2026-12-11T12:00:00Z',
      }).toEntity();

      expect(entity.topicId, 204);
      expect(entity.masteryPercent, 67);
    });
  });

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group('MasteryScreen (${locale.languageCode.toUpperCase()})', () {
      late _MockAuthRepository authRepo;
      late _MockCoursesRepository coursesRepo;
      late _MockMasteryRepository masteryRepo;

      setUp(() {
        authRepo = _MockAuthRepository();
        coursesRepo = _MockCoursesRepository();
        masteryRepo = _MockMasteryRepository();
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
            masteryRepositoryProvider.overrideWithValue(masteryRepo),
            localeControllerProvider.overrideWith(
              () => _FixedLocaleController(locale),
            ),
          ],
        );
        addTearDown(container.dispose);
        return container;
      }

      testWidgets(
        'renders loading, error with retry, empty state, and assessed + unassessed topics',
        (tester) async {
          final completer = Completer<List<TopicMasteryEntity>>();
          var calls = 0;
          when(() => coursesRepo.fetchTopics(2)).thenAnswer((_) async {
            if (calls <= 2) {
              return const <CourseTopicEntity>[];
            }
            return topics;
          });
          when(() => masteryRepo.fetchCourseMastery(2)).thenAnswer((_) {
            calls += 1;
            if (calls == 1) {
              return completer.future;
            }
            if (calls == 2) {
              return Future<List<TopicMasteryEntity>>.value(
                const <TopicMasteryEntity>[],
              );
            }
            return Future<List<TopicMasteryEntity>>.value(<TopicMasteryEntity>[
              TopicMasteryEntity(
                topicId: 204,
                mastery: 0.75,
                updatedAt: DateTime.utc(2026, 12, 11),
              ),
            ]);
          });

          final container = createContainer();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const StudyCoachApp(),
            ),
          );
          await tester.pumpAndSettle();

          container.read(appRouterProvider).go('/courses/2/mastery');
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          // Complete with error -> error state
          completer.completeError(
            const ApiException(kind: ApiErrorKind.server),
          );
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(Scaffold))),
            expectedDirection,
          );

          // Retry -> empty state
          await tester.tap(
            find.text(locale.languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'),
          );
          await tester.pumpAndSettle();

          expect(
            find.text(
              locale.languageCode == 'ar'
                  ? 'لم تبدأ أي اختبارات بعد'
                  : 'No quiz attempts recorded yet',
            ),
            findsOneWidget,
          );

          // Refresh -> happy path (topic 204 = 75%, topic 201 = not started)
          await tester.tap(find.byKey(const Key('mastery_refresh_button')));
          await tester.pumpAndSettle();

          expect(find.text('75%'), findsOneWidget);
          expect(
            find.text(
              locale.languageCode == 'ar' ? 'لم يبدأ بعد' : 'Not started',
            ),
            findsOneWidget,
          );
        },
      );
    });
  }
}
