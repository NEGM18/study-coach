import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';

void main() {
  group('UploadOutcome.fromResponse', () {
    test(
      'a new upload, and older APIs without the field, are new lectures',
      () {
        expect(
          UploadOutcome.fromResponse(const <String, Object?>{
            'lecture_id': 1,
            'status': 'pending',
            'is_shared': false,
            'is_own_upload': true,
          }),
          UploadOutcome.newLecture,
        );
        expect(
          UploadOutcome.fromResponse(const <String, Object?>{
            'lecture_id': 1,
            'status': 'pending',
          }),
          UploadOutcome.newLecture,
        );
      },
    );

    test("a classmate's finished lecture is ready at once", () {
      final outcome = UploadOutcome.fromResponse(const <String, Object?>{
        'lecture_id': 7,
        'status': 'done',
        'is_shared': true,
        'is_own_upload': false,
      });
      expect(outcome, UploadOutcome.sharedReady);
      expect(outcome.isFromClassmate, isTrue);
    });

    test("a classmate's lecture still processing is shared too", () {
      final outcome = UploadOutcome.fromResponse(const <String, Object?>{
        'lecture_id': 7,
        'status': 'processing',
        'is_shared': true,
        'is_own_upload': false,
      });
      expect(outcome, UploadOutcome.sharedProcessing);
      expect(outcome.isFromClassmate, isTrue);
    });

    test('the same file from the same student is their earlier lecture', () {
      final outcome = UploadOutcome.fromResponse(const <String, Object?>{
        'lecture_id': 7,
        'status': 'done',
        'is_shared': true,
        'is_own_upload': true,
      });
      expect(outcome, UploadOutcome.ownAgain);
      expect(outcome.isFromClassmate, isFalse);
    });
  });

  test('a lecture says whether a classmate uploaded it', () {
    Map<String, Object?> row({Object? shared}) => <String, Object?>{
      'lecture_id': 3,
      'course_id': 1,
      'title': 'Lecture 3',
      'source_type': 'audio',
      'status': 'done',
      'created_at': '2026-12-23T10:00:00Z',
      'shared_by_classmate': ?shared,
    };

    expect(Lecture.fromJson(row(shared: true)).isSharedByClassmate, isTrue);
    expect(Lecture.fromJson(row(shared: false)).isSharedByClassmate, isFalse);
    expect(Lecture.fromJson(row()).isSharedByClassmate, isFalse);
  });
}
