import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/data/lecture_uploader.dart';
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';
import 'package:study_coach/features/lectures/presentation/upload_controller.dart';

import 'fake_lecture_recorder.dart';
import 'fake_upload_api.dart';

final List<int> _bytes = List<int>.generate(10, (i) => i);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeUploadApi api;
  late MemoryPendingUploadStore store;
  late FakeRecordingStore recordings;
  late ProviderContainer container;

  UploadController controller() =>
      container.read(uploadControllerProvider.notifier);

  UploadTask? task() => container.read(uploadControllerProvider);

  ProviderContainer makeContainer() {
    final made = ProviderContainer(
      overrides: [
        lectureUploaderProvider.overrideWithValue(LectureUploader(api)),
        pendingUploadStoreProvider.overrideWithValue(store),
        recordingStoreProvider.overrideWithValue(recordings),
        uploadClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 23)),
      ],
    );
    addTearDown(made.dispose);
    made.listen(uploadControllerProvider, (_, _) {});
    return made;
  }

  Future<void> startUpload({String? recordingPath}) => controller().start(
    courseId: 3,
    title: 'Lecture 7',
    sourceType: 'audio',
    contentType: 'audio/mp4',
    fileName: 'lec7.m4a',
    bytes: _bytes,
    recordingPath: recordingPath,
  );

  setUp(() {
    api = FakeUploadApi();
    store = MemoryPendingUploadStore();
    recordings = FakeRecordingStore();
    container = makeContainer();
  });

  test('sends the lecture, then forgets the saved copy', () async {
    await startUpload();
    expect(task()!.phase, UploadPhase.done);
    expect(task()!.progress, 1);
    expect(task()!.lectureId, 77);
    expect(task()!.outcome, UploadOutcome.newLecture);
    expect(api.wholeBytes, _bytes);
    expect(store.task, isNull);
    expect(store.files, isEmpty);
  });

  test('a dropped connection waits, then resumes from the server', () async {
    api.failOnPart = 1;
    await startUpload();
    expect(task()!.phase, UploadPhase.waitingForNetwork);
    expect(task()!.sentBytes, greaterThanOrEqualTo(4));
    // Saved with the server's upload, ready to resume after a restart too.
    expect(store.task!.uploadId, 'up0');
    expect(store.files, hasLength(1));

    api.calls.clear();
    controller().retryNow();
    await pumpEventQueue();
    expect(task()!.phase, UploadPhase.done);
    expect(api.calls, <String>['state up0', 'put 1', 'put 2', 'complete']);
    expect(api.wholeBytes, _bytes);
  });

  test('cancel stops the upload and drops the server parts', () async {
    api.failOnPart = 0;
    await startUpload();
    expect(task()!.phase, UploadPhase.waitingForNetwork);
    await controller().cancel();
    expect(task()!.phase, UploadPhase.cancelled);
    await pumpEventQueue();
    expect(api.cancelled, <String>['up0']);
    expect(store.task, isNull);
    expect(store.files, isEmpty);
    controller().dismiss();
    expect(task(), isNull);
  });

  test(
    'an upload cut off by closing the app goes on at the next start',
    () async {
      api.failOnPart = 2;
      await startUpload();
      expect(store.task, isNotNull);

      // A new app session: same phone storage, same server.
      final saved = store.task!;
      final restarted = makeContainer();
      await pumpEventQueue();
      final resumed = restarted.read(uploadControllerProvider);
      expect(resumed!.phase, UploadPhase.done);
      expect(resumed.localId, saved.localId);
      expect(api.wholeBytes, _bytes);
    },
  );

  test('a refused file fails without retrying', () async {
    api.startError = apiError(415);
    await startUpload();
    expect(task()!.phase, UploadPhase.failed);
    expect(task()!.isMembershipMissing, isFalse);
    expect(store.task, isNull);
  });

  test(
    'a course the student is not in is told apart from a bad file',
    () async {
      recordings.files['rec.m4a'] = 10;
      api.startError = apiError(403);
      await startUpload(recordingPath: 'rec.m4a');
      expect(task()!.phase, UploadPhase.failed);
      expect(task()!.isMembershipMissing, isTrue);
      expect(recordings.files, contains('rec.m4a'));
    },
  );

  test('a fair-use limit stops the upload and says which one', () async {
    api.startError = const ApiException(
      kind: ApiErrorKind.badResponse,
      message: 'limit',
      statusCode: 429,
      data: <String, Object?>{
        'code': 'usage_limit_reached',
        'metric': 'lecture_minutes',
        'used': 300,
        'limit': 300,
      },
    );
    await startUpload();
    expect(task()!.phase, UploadPhase.limited);
    expect(task()!.limit!.metric, 'lecture_minutes');
    // Not retried like a busy server's 429.
    expect(api.calls, <String>['start']);
    expect(store.task, isNull);
  });

  test('a recording is deleted from the phone only once it is sent', () async {
    const path = '/docs/lecture_recordings/c3_rec_20261223_090000.m4a';
    recordings.files[path] = _bytes.length;
    api.startError = apiError(415);
    await startUpload(recordingPath: path);
    expect(recordings.files.containsKey(path), isTrue);

    controller().dismiss();
    api.startError = null;
    await startUpload(recordingPath: path);
    expect(task()!.phase, UploadPhase.done);
    expect(recordings.files.containsKey(path), isFalse);
    // A recording is already on disk: no second copy was made.
    expect(store.files, isEmpty);
  });
}
