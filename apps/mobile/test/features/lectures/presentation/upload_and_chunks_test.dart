import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/features/auth/domain/auth_repository.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';
import 'package:study_coach/features/courses/presentation/courses_providers.dart';
import 'package:study_coach/features/lectures/data/lecture_models.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/domain/lecture_file_picker.dart';
import 'package:study_coach/features/lectures/domain/lectures_repository.dart';
import 'package:study_coach/features/lectures/presentation/lectures_providers.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCoursesRepository extends Mock implements CoursesRepository {}

class _MockLecturesRepository extends Mock implements LecturesRepository {}

class _MockLectureFilePicker extends Mock implements LectureFilePicker {}

class _FixedLocaleController extends LocaleController {
  _FixedLocaleController(this._locale);

  final Locale _locale;

  @override
  Locale build() => _locale;
}

class _FakeResolvedLectureUpload extends Fake
    implements ResolvedLectureUpload {}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeResolvedLectureUpload());
  });

  const signedInUser = AuthUser(
    id: '12345678-1234-4234-9234-123456789abc',
    email: 'student@studycoach.test',
  );

  const schedulingTopic = CourseTopicEntity(
    topicId: 204,
    courseId: 2,
    name: 'CPU Scheduling Algorithms',
    description: 'Preemptive and non-preemptive CPU scheduling.',
  );

  group('Lecture DTO snake_case JSON contracts', () {
    test('parses QueuedLectureDto, LectureDto, and LectureChunkDto', () {
      final queued = QueuedLectureDto.fromJson(<String, dynamic>{
        'lecture_id': 7,
        'job_id': 15,
        'status': 'pending',
      }).toEntity();

      final lecture = LectureDto.fromJson(<String, dynamic>{
        'lecture_id': 7,
        'course_id': 2,
        'title': 'OS Week 3',
        'source_type': 'audio',
        'status': 'done',
        'created_at': '2026-12-11T10:00:00Z',
      }).toEntity();

      final chunk = LectureChunkDto.fromJson(<String, dynamic>{
        'chunk_id': 'l7_s001',
        'course_id': 2,
        'lecture_id': 7,
        'text': 'Round Robin assigns a fixed time quantum.',
        'slide_no': 3,
        'lang': 'en',
        'topic_id': 204,
        'topic_confidence': 0.88,
      }).toEntity();

      expect(queued.lectureId, 7);
      expect(queued.status, LectureStatus.pending);
      expect(lecture.sourceType, LectureSourceType.audio);
      expect(lecture.status, LectureStatus.done);
      expect(chunk.topicId, 204);
      expect(chunk.slideNo, 3);
    });
  });

  for (final (locale, expectedDirection) in <(Locale, TextDirection)>[
    (const Locale('ar'), TextDirection.rtl),
    (const Locale('en'), TextDirection.ltr),
  ]) {
    group(
      'Upload, Job Polling & Topic-Tagged Chunks (${locale.languageCode.toUpperCase()})',
      () {
        late _MockAuthRepository authRepo;
        late _MockCoursesRepository coursesRepo;
        late _MockLecturesRepository lecturesRepo;
        late _MockLectureFilePicker filePicker;

        setUp(() {
          authRepo = _MockAuthRepository();
          coursesRepo = _MockCoursesRepository();
          lecturesRepo = _MockLecturesRepository();
          filePicker = _MockLectureFilePicker();

          when(() => authRepo.currentUser).thenReturn(signedInUser);
          when(
            () => authRepo.authStateChanges,
          ).thenAnswer((_) => const Stream<AuthUser?>.empty());
          when(
            () => coursesRepo.fetchCourses(),
          ).thenAnswer((_) async => const <CourseEntity>[]);
          when(
            () => coursesRepo.fetchTopics(2),
          ).thenAnswer((_) async => const <CourseTopicEntity>[schedulingTopic]);
          when(
            () => lecturesRepo.fetchCourseLectures(2),
          ).thenAnswer((_) async => const <LectureEntity>[]);
        });

        ProviderContainer createContainer() {
          final container = ProviderContainer(
            overrides: [
              authRepositoryProvider.overrideWithValue(authRepo),
              coursesRepositoryProvider.overrideWithValue(coursesRepo),
              lecturesRepositoryProvider.overrideWithValue(lecturesRepo),
              lectureFilePickerProvider.overrideWithValue(filePicker),
              lecturePollIntervalProvider.overrideWithValue(
                const Duration(seconds: 2),
              ),
              localeControllerProvider.overrideWith(
                () => _FixedLocaleController(locale),
              ),
            ],
          );
          addTearDown(container.dispose);
          return container;
        }

        testWidgets(
          'blocks oversized (>50MB) and unsupported files, then uploads valid PDF and polls job to done chunks',
          (tester) async {
            final container = createContainer();
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: const StudyCoachApp(),
              ),
            );
            await tester.pumpAndSettle();

            container.read(appRouterProvider).go('/courses/2/upload');
            await tester.pumpAndSettle();

            expect(
              Directionality.of(tester.element(find.byType(Scaffold))),
              expectedDirection,
            );

            // 1. Empty title check
            await tester.tap(find.byKey(const Key('upload_submit_button')));
            await tester.pumpAndSettle();
            expect(
              find.text(
                locale.languageCode == 'ar'
                    ? 'يرجى إدخال عنوان المحاضرة.'
                    : 'Please enter a lecture title.',
              ),
              findsOneWidget,
            );

            await tester.enterText(
              find.byKey(const Key('upload_title_field')),
              'CPU Scheduling Lecture',
            );

            // 2. Unsupported file check (.exe)
            when(() => filePicker.pickLectureFile()).thenAnswer(
              (_) async => PickedLectureFile(
                name: 'virus.exe',
                sizeBytes: 128,
                bytes: Uint8List.fromList(<int>[1, 2, 3]),
                extension: 'exe',
              ),
            );
            await tester.tap(find.byKey(const Key('upload_pick_file_button')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const Key('upload_submit_button')));
            await tester.pumpAndSettle();

            expect(
              find.text(
                locale.languageCode == 'ar'
                    ? 'نوع الملف غير مدعوم لهذا المصدر.'
                    : 'Unsupported file type for this lecture source.',
              ),
              findsOneWidget,
            );

            // 3. Oversized file check (>50 MB)
            when(() => filePicker.pickLectureFile()).thenAnswer(
              (_) async => PickedLectureFile(
                name: 'huge_lecture.pdf',
                sizeBytes: 50000001,
                bytes: Uint8List(0),
                extension: 'pdf',
              ),
            );
            await tester.tap(find.byKey(const Key('upload_pick_file_button')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const Key('upload_submit_button')));
            await tester.pumpAndSettle();

            expect(
              find.text(
                locale.languageCode == 'ar'
                    ? 'حجم الملف يتجاوز الحد المسموح (50 ميجابايت).'
                    : 'File size exceeds the 50 MB upload limit.',
              ),
              findsOneWidget,
            );

            verifyNever(
              () => lecturesRepo.uploadLecture(
                courseId: any(named: 'courseId'),
                upload: any(named: 'upload'),
                onProgress: any(named: 'onProgress'),
              ),
            );

            // 4. Valid PDF upload -> navigates to lecture detail and polls pending -> processing -> done
            final pdfBytes = Uint8List.fromList(
              utf8.encode('%PDF-1.4 content'),
            );
            when(() => filePicker.pickLectureFile()).thenAnswer(
              (_) async => PickedLectureFile(
                name: 'scheduling.pdf',
                sizeBytes: pdfBytes.length,
                bytes: pdfBytes,
                extension: 'pdf',
              ),
            );
            when(
              () => lecturesRepo.uploadLecture(
                courseId: 2,
                upload: any(named: 'upload'),
                onProgress: any(named: 'onProgress'),
              ),
            ).thenAnswer(
              (_) async => const QueuedLectureEntity(
                lectureId: 42,
                jobId: 99,
                status: LectureStatus.pending,
              ),
            );

            final statuses = <LectureStatus>[
              LectureStatus.pending,
              LectureStatus.processing,
              LectureStatus.done,
            ];
            var pollIndex = 0;
            when(() => lecturesRepo.fetchLecture(42)).thenAnswer((_) async {
              final current =
                  statuses[pollIndex < statuses.length
                      ? pollIndex
                      : statuses.length - 1];
              pollIndex += 1;
              return LectureEntity(
                lectureId: 42,
                courseId: 2,
                title: 'CPU Scheduling Lecture',
                sourceType: LectureSourceType.pdf,
                status: current,
                createdAt: DateTime.utc(2026, 12, 11),
              );
            });

            final longChunkText =
                'Round Robin scheduling assigns a fixed time quantum to each ready process in a circular queue. ' *
                3;
            when(() => lecturesRepo.fetchLectureChunks(42)).thenAnswer(
              (_) async => <LectureChunkEntity>[
                LectureChunkEntity(
                  chunkId: 'l42_s001',
                  courseId: 2,
                  lectureId: 42,
                  text: longChunkText,
                  lang: 'en',
                  slideNo: 1,
                  topicId: 204,
                  topicConfidence: 0.92,
                ),
              ],
            );

            await tester.tap(find.byKey(const Key('upload_pick_file_button')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const Key('upload_submit_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));

            // Initial poll: pending
            expect(
              find.text(
                locale.languageCode == 'ar' ? 'في قائمة الانتظار' : 'Queued',
              ),
              findsOneWidget,
            );

            // Advance 2s timer -> processing
            await tester.pump(const Duration(seconds: 2));
            await tester.pump(const Duration(milliseconds: 100));
            expect(
              find.text(
                locale.languageCode == 'ar' ? 'جارٍ المعالجة' : 'Processing',
              ),
              findsOneWidget,
            );

            // Advance 2s timer -> done -> renders Topic-Tagged Chunks!
            await tester.pump(const Duration(seconds: 2));
            await tester.pumpAndSettle();

            expect(
              find.byKey(const Key('chunk_card_l42_s001')),
              findsOneWidget,
            );
            expect(find.text('CPU Scheduling Algorithms'), findsOneWidget);

            // Tap Read more on long chunk
            await tester.tap(
              find.byKey(const Key('chunk_expand_button_l42_s001')),
            );
            await tester.pumpAndSettle();
            expect(
              find.text(locale.languageCode == 'ar' ? 'عرض أقل' : 'Show less'),
              findsOneWidget,
            );

            // Tap Topic Tag chip -> opens matched syllabus topic sheet
            await tester.tap(
              find.byKey(const Key('chunk_topic_chip_l42_s001')),
            );
            await tester.pumpAndSettle();
            expect(
              find.text('Preemptive and non-preemptive CPU scheduling.'),
              findsOneWidget,
            );
          },
        );

        testWidgets(
          'renders empty chunks state when processed lecture has zero chunks',
          (tester) async {
            when(() => lecturesRepo.fetchLecture(55)).thenAnswer(
              (_) async => LectureEntity(
                lectureId: 55,
                courseId: 2,
                title: 'Empty Lecture',
                sourceType: LectureSourceType.audio,
                status: LectureStatus.done,
                createdAt: DateTime.utc(2026, 12, 11),
              ),
            );
            when(
              () => lecturesRepo.fetchLectureChunks(55),
            ).thenAnswer((_) async => const <LectureChunkEntity>[]);

            final container = createContainer();
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: const StudyCoachApp(),
              ),
            );
            await tester.pumpAndSettle();

            container.read(appRouterProvider).go('/courses/2/lectures/55');
            await tester.pumpAndSettle();

            expect(
              find.text(
                locale.languageCode == 'ar'
                    ? 'لا توجد مقاطع نصية مستخرجة لهذه المحاضرة.'
                    : 'No extracted chunks found for this lecture.',
              ),
              findsOneWidget,
            );
          },
        );
      },
    );
  }
}
