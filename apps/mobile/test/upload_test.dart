import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/lectures/domain/upload.dart';

import 'support/fake.dart';

void main() {
  test('reject empty and oversized files before network I/O', () async {
    for (final (size, problem) in [
      (0, UploadError.unreadable),
      (50000001, UploadError.size),
    ]) {
      final fake = Fixture();
      final upload = UploadController(
        fake.api,
        () async =>
            XFile.fromData(Uint8List(0), path: 'test.pdf', length: size),
      );
      addTearDown(upload.dispose);
      expect(await upload.choose(), isNull);
      expect(upload.error, problem);
      expect(await upload.upload(1, 'lecture'), isNull);
      expect(fake.calls, isEmpty);
    }
  });

  test('audio uses raw bytes, MIME and course query fields', () async {
    final fake = Fixture();
    final upload = UploadController(
      fake.api,
      () async => XFile.fromData(
        Uint8List.fromList([5, 7, 11]),
        path: 'Graph.M4A',
        length: 3,
      ),
    );
    addTearDown(upload.dispose);
    expect(await upload.choose(), 'Graph');
    expect(await upload.upload(4, ' Graph '), 5);
    final call = fake.calls.single;
    expect(call.contentType, 'audio/mp4');
    expect(call.uri.queryParameters, {
      'course_id': '4',
      'title': 'Graph',
      'source_type': 'audio',
    });
    expect(fake.uploadBytes, [5, 7, 11]);
  });
}
