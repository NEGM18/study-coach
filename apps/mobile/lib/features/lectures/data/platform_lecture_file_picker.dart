import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/domain/lecture_file_picker.dart';

class PlatformLectureFilePicker implements LectureFilePicker {
  const PlatformLectureFilePicker();

  @override
  Future<PickedLectureFile?> pickLectureFile() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) {
      return null;
    }
    final size = picked.lengthSync() ?? await picked.length() ?? 0;
    if (size > maxLectureUploadBytes) {
      return PickedLectureFile(
        name: picked.name,
        sizeBytes: size,
        bytes: Uint8List(0),
        extension: picked.extension,
      );
    }
    final bytes = await picked.readAsBytes();
    return PickedLectureFile(
      name: picked.name,
      sizeBytes: bytes.length,
      bytes: bytes,
      extension: picked.extension,
    );
  }
}
