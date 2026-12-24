import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/data/lecture_uploader.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';
import 'package:study_coach/features/lectures/presentation/upload_controller.dart';
import 'package:study_coach/features/lectures/presentation/upload_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'fake_lecture_recorder.dart';
import 'fake_upload_api.dart';

class _MockApi extends Mock implements StudyCoachApi;

void main() {
  late FakeUploadApi uploads;
  late _MockApi api;
  late FakeRecordingStore recordings;

  setUp(() {
    uploads = FakeUploadApi()..startError = apiError(403);
    api = _MockApi();
    recordings = FakeRecordingStore();
    recordings.files['rec.m4a'] = 10;
  });

  Future<ProviderContainer> sendRecording(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studyCoachApiProvider.overrideWithValue(api),
          lectureUploaderProvider.overrideWithValue(LectureUploader(uploads)),
          pendingUploadStoreProvider.overrideWithValue(
            MemoryPendingUploadStore(),
          ),
          recordingStoreProvider.overrideWithValue(recordings),
          coursesProvider.overrideWith(
            (ref) async => const <Course>[
              Course(id: 9, code: 'OS', name: 'Operating Systems'),
            ],
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Course 9 is not among the student's courses.
          home: UploadScreen(initialCourseId: 9, recordingPath: 'rec.m4a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(UploadScreen)),
    );
    await tester.tap(find.text('Upload lecture').last);
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('joins the course and sends the same recording', (tester) async {
    when(() => api.joinCourse(9)).thenAnswer((_) async {
      uploads.startError = null;
      return <String, Object?>{'course_id': 9, 'role': 'student'};
    });
    final container = await sendRecording(tester);
    expect(find.textContaining("hasn't joined this course"), findsOneWidget);
    expect(find.textContaining('type and size'), findsNothing);

    await tester.tap(find.text('Join course and send'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    verify(() => api.joinCourse(9)).called(1);
    expect(container.read(uploadControllerProvider)!.phase, UploadPhase.done);
    expect(uploads.wholeBytes, hasLength(10));
  });

  testWidgets('a failed join says so and keeps the recording', (tester) async {
    when(() => api.joinCourse(9)).thenThrow(apiError(null));
    await sendRecording(tester);

    await tester.tap(find.text('Join course and send'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.textContaining("Couldn't join the course"), findsOneWidget);
    expect(find.text('Join course and send'), findsOneWidget);
    expect(recordings.files, contains('rec.m4a'));
  });
}
