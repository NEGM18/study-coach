import 'package:study_coach/features/lectures/domain/lecture_entities.dart';

abstract interface class LectureFilePicker {
  Future<PickedLectureFile?> pickLectureFile();
}
