import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/courses/data/course_models.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/domain/lectures_repository.dart';
import 'package:study_coach/features/lectures/presentation/lectures_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _MockLecturesRepository extends Mock implements LecturesRepository {}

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

  const osCourse = CourseEntity(
    courseId: 2,
    code: 'os',
    name: 'Operating Systems',
    nameAr: 'نظم التشغيل',
    description: 'Processes, threads, scheduling, and virtual memory.',
  );

  const sampleTopics = <CourseTopicEntity>[
    CourseTopicEntity(
      topicId: 204,
      courseId: 2,
      name: 'CPU Scheduling Algorithms',
      description: 'Round Robin and SJF.',
    ),
    CourseTopicEntity(
      topicId: 213,
      courseId: 2,
      name: 'other',
      description: 'Logistics.',
    ),
  ];

  group('CourseDto & TopicDto snake_case JSON contracts', () {
    test('deserializes snake_case fields from /api/v1/courses and /topics', () {
      final course = CourseDto.fromJson(<String, dynamic>{
        'course_id': 2,
        'code': 'os',
        'name': 'Operating Systems',
        'name_ar': 'نظم التشغيل',
        'description': 'OS course',
      }).toEntity();

      final topic = TopicDto.fromJson(<String, dynamic>{
        'topic_id': 204,
        'course_id': 2,
        'name': 'CPU Scheduling Algorithms',
        'description': 'Scheduling',
      }).toEntity();

      expect(course.courseId, 2);
      expect(course.displayName('ar'), 'نظم التشغيل');
      expect(course.displayName('en'), 'Operating Systems');
      expect(topic.topicId, 204);
      expect(topic.isSyllabusTopic, isTrue);
    });
  });

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group('Courses & CourseDetail (${locale.languageCode.toUpperCase()})', () {
      late _MockAuthRepository authRepo;
      late _MockCoursesRepository coursesRepo;
      late _MockLecturesRepository lecturesRepo;

      setUp(() {
        authRepo = _MockAuthRepository();
        coursesRepo = _MockCoursesRepository();
        lecturesRepo = _MockLecturesRepository();
        when(() => authRepo.currentUser).thenReturn(signedInUser);
        when(
          () => authRepo.authStateChanges,
        ).thenAnswer((_) => const Stream<AuthUser?>.empty());
      });

      Widget buildApp() {
        return ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            coursesRepositoryProvider.overrideWithValue(coursesRepo),
            lecturesRepositoryProvider.overrideWithValue(lecturesRepo),
            localeControllerProvider.overrideWith(
              () => _FixedLocaleController(locale),
            ),
          ],
          child: const StudyCoachApp(),
        );
      }

      testWidgets(
        'renders loading, error with retry, and empty courses states',
        (tester) async {
          final completer = Completer<List<CourseEntity>>();
          var calls = 0;
          when(() => coursesRepo.fetchCourses()).thenAnswer((_) {
            calls += 1;
            if (calls == 1) {
              return completer.future;
            }
            if (calls == 2) {
              return Future<List<CourseEntity>>.error(
                const ApiException(kind: ApiErrorKind.server),
              );
            }
            return Future<List<CourseEntity>>.value(const <CourseEntity>[]);
          });

          await tester.pumpWidget(buildApp());
          await tester.pump();

          expect(
            Directionality.of(tester.element(find.byType(Scaffold))),
            expectedDirection,
          );
          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          completer.completeError(
            const ApiException(kind: ApiErrorKind.server),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.text(locale.languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.text(locale.languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'),
          );
          await tester.pumpAndSettle();

          expect(
            find.text(
              locale.languageCode == 'ar'
                  ? 'لا توجد مقررات متاحة حاليًا'
                  : 'No courses available yet',
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'lists localized course, handles 403 join prompt, and displays topics & lectures',
        (tester) async {
          var isEnrolled = false;
          when(
            () => coursesRepo.fetchCourses(),
          ).thenAnswer((_) async => const <CourseEntity>[osCourse]);
          when(() => coursesRepo.fetchTopics(2)).thenAnswer((_) async {
            if (!isEnrolled) {
              throw const ApiException(
                kind: ApiErrorKind.forbidden,
                statusCode: 403,
              );
            }
            return sampleTopics;
          });
          when(() => lecturesRepo.fetchCourseLectures(2)).thenAnswer((_) async {
            if (!isEnrolled) {
              throw const ApiException(
                kind: ApiErrorKind.forbidden,
                statusCode: 403,
              );
            }
            return <LectureEntity>[
              LectureEntity(
                lectureId: 10,
                courseId: 2,
                title: 'Lecture 1 - Scheduling',
                sourceType: LectureSourceType.pdf,
                status: LectureStatus.done,
                createdAt: DateTime.utc(2026, 12, 10),
              ),
            ];
          });
          when(() => coursesRepo.joinCourse(2)).thenAnswer((_) async {
            isEnrolled = true;
          });

          await tester.pumpWidget(buildApp());
          await tester.pumpAndSettle();

          final expectedCourseName = locale.languageCode == 'ar'
              ? 'نظم التشغيل'
              : 'Operating Systems';
          expect(find.text(expectedCourseName), findsOneWidget);

          await tester.tap(find.byKey(const Key('course_card_2')));
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('join_course_button')), findsOneWidget);

          await tester.tap(find.byKey(const Key('join_course_button')));
          await tester.pumpAndSettle();

          verify(() => coursesRepo.joinCourse(2)).called(1);
          expect(find.text('CPU Scheduling Algorithms'), findsOneWidget);
          expect(find.text('other'), findsNothing);
          expect(find.text('Lecture 1 - Scheduling'), findsOneWidget);
        },
      );
    });
  }
}
