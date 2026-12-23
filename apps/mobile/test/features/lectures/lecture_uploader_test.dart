import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/lectures/data/lecture_uploader.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';

import 'fake_upload_api.dart';

UploadTask _task({String? uploadId, int size = 10}) => UploadTask(
  localId: 'u1',
  courseId: 3,
  title: 'Lecture 7',
  sourceType: 'audio',
  contentType: 'audio/mp4',
  fileName: 'lec7.m4a',
  filePath: '/support/pending_uploads/u1.m4a',
  totalBytes: size,
  uploadId: uploadId,
);

final List<int> _bytes = List<int>.generate(10, (i) => i);

void main() {
  late FakeUploadApi api;
  late LectureUploader uploader;
  late List<int> progress;
  late List<String> ids;
  late bool finishing;

  Future<Map<String, Object?>> send(UploadTask task, {CancelToken? cancel}) =>
      uploader.send(
        task,
        _bytes,
        onUploadId: ids.add,
        onProgress: progress.add,
        onFinishing: () => finishing = true,
        cancelToken: cancel,
      );

  setUp(() {
    api = FakeUploadApi();
    uploader = LectureUploader(api);
    progress = <int>[];
    ids = <String>[];
    finishing = false;
  });

  test('sends every part and reports bytes really sent', () async {
    final result = await send(_task());
    expect(result['lecture_id'], 77);
    expect(ids, <String>['up0']);
    expect(api.calls, <String>['start', 'put 0', 'put 1', 'put 2', 'complete']);
    expect(api.wholeBytes, _bytes);
    expect(finishing, isTrue);
    // Starts at 0, moves mid-part, never goes backwards, ends at the size.
    expect(progress.first, 0);
    expect(progress, containsAllInOrder(<int>[2, 4, 6, 8, 9, 10]));
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
    expect(progress.last, 10);
  });

  test('after a drop it sends only the parts the server is missing', () async {
    api.failOnPart = 1;
    await expectLater(send(_task()), throwsA(isA<UploadInterrupted>()));
    expect(api.parts['up0']!.keys, <int>[0]);

    api.calls.clear();
    progress.clear();
    await send(_task(uploadId: ids.single));
    expect(api.calls, <String>['state up0', 'put 1', 'put 2', 'complete']);
    expect(progress.first, 4); // picks up from what the server has
    expect(api.wholeBytes, _bytes);
  });

  test('an expired upload starts over once', () async {
    await send(_task());
    api.stateError = apiError(410);
    api.calls.clear();
    ids.clear();
    final result = await send(_task(uploadId: 'up0'));
    expect(result['lecture_id'], 77);
    expect(api.calls.first, 'state up0');
    expect(api.calls[1], 'start');
    expect(ids, <String>['up1']);
  });

  test(
    'an API without resumable uploads gets the whole file with real %',
    () async {
      api.hasResumable = false;
      final result = await send(_task());
      expect(result['lecture_id'], 78);
      expect(api.calls, <String>['start', 'whole']);
      expect(ids, isEmpty);
      expect(progress, <int>[0, 3, 10]);
      expect(finishing, isTrue);
    },
  );

  test('errors are sorted into retry later, refused and cancelled', () async {
    api.startError = apiError(503);
    await expectLater(send(_task()), throwsA(isA<UploadInterrupted>()));
    api.startError = apiError(null, kind: ApiErrorKind.timeout);
    await expectLater(send(_task()), throwsA(isA<UploadInterrupted>()));
    api.startError = apiError(415);
    await expectLater(send(_task()), throwsA(isA<UploadRefused>()));
    api.startError = null;

    final cancel = CancelToken()..cancel();
    await expectLater(
      send(_task(), cancel: cancel),
      throwsA(isA<UploadCancelled>()),
    );
  });

  test('waits grow and stop at 30 seconds', () {
    expect(retryDelay(1), const Duration(seconds: 2));
    expect(retryDelay(3), const Duration(seconds: 8));
    expect(retryDelay(10), const Duration(seconds: 30));
  });
}
