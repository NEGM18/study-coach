import 'package:flutter/foundation.dart';

const int maxLectureUploadBytes = 50000000;

enum LectureSourceType {
  pdf,
  slides,
  audio;

  static LectureSourceType fromWire(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'pdf' => LectureSourceType.pdf,
      'slides' => LectureSourceType.slides,
      'audio' => LectureSourceType.audio,
      _ => LectureSourceType.pdf,
    };
  }
}

enum LectureStatus {
  pending,
  processing,
  done,
  failed;

  bool get isActiveJob =>
      this == LectureStatus.pending || this == LectureStatus.processing;

  static LectureStatus fromWire(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'pending' => LectureStatus.pending,
      'processing' => LectureStatus.processing,
      'done' => LectureStatus.done,
      'failed' => LectureStatus.failed,
      _ => LectureStatus.pending,
    };
  }
}

@immutable
class LectureEntity {
  const LectureEntity({
    required this.lectureId,
    required this.courseId,
    required this.title,
    required this.sourceType,
    required this.status,
    required this.createdAt,
  });

  final int lectureId;
  final int courseId;
  final String title;
  final LectureSourceType sourceType;
  final LectureStatus status;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LectureEntity &&
          other.lectureId == lectureId &&
          other.courseId == courseId &&
          other.title == title &&
          other.sourceType == sourceType &&
          other.status == status &&
          other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(lectureId, courseId, title, sourceType, status, createdAt);
}

@immutable
class QueuedLectureEntity {
  const QueuedLectureEntity({
    required this.lectureId,
    required this.jobId,
    required this.status,
  });

  final int lectureId;
  final int jobId;
  final LectureStatus status;
}

@immutable
class LectureChunkEntity {
  const LectureChunkEntity({
    required this.chunkId,
    required this.courseId,
    required this.lectureId,
    required this.text,
    required this.lang,
    this.slideNo,
    this.topicId,
    this.topicConfidence,
    this.startS,
    this.endS,
  });

  final String chunkId;
  final int courseId;
  final int lectureId;
  final String text;
  final String lang;
  final int? slideNo;
  final int? topicId;
  final double? topicConfidence;
  final double? startS;
  final double? endS;
}

@immutable
class PickedLectureFile {
  const PickedLectureFile({
    required this.name,
    required this.sizeBytes,
    required this.bytes,
    this.extension,
  });

  final String name;
  final int sizeBytes;
  final Uint8List bytes;
  final String? extension;

  String get normalizedExtension {
    final raw = extension?.trim();
    if (raw != null && raw.isNotEmpty) {
      return raw.startsWith('.')
          ? raw.substring(1).toLowerCase()
          : raw.toLowerCase();
    }
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == name.length - 1) {
      return '';
    }
    return name.substring(dotIndex + 1).toLowerCase();
  }
}

enum UploadValidationIssue {
  titleRequired,
  fileRequired,
  unsupportedFileType,
  fileTooLarge,
}

@immutable
class ResolvedLectureUpload {
  const ResolvedLectureUpload({
    required this.title,
    required this.sourceType,
    required this.contentType,
    required this.bytes,
  });

  final String title;
  final LectureSourceType sourceType;
  final String contentType;
  final Uint8List bytes;
}

abstract final class LectureUploadValidator {
  static const Map<String, (LectureSourceType, String)>
  _extensionMap = <String, (LectureSourceType, String)>{
    'pdf': (LectureSourceType.pdf, 'application/pdf'),
    'ppt': (LectureSourceType.slides, 'application/vnd.ms-powerpoint'),
    'pptx': (
      LectureSourceType.slides,
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    ),
    'aac': (LectureSourceType.audio, 'audio/aac'),
    'flac': (LectureSourceType.audio, 'audio/flac'),
    'm4a': (LectureSourceType.audio, 'audio/mp4'),
    'mp3': (LectureSourceType.audio, 'audio/mpeg'),
    'wav': (LectureSourceType.audio, 'audio/wav'),
  };

  static List<String> get supportedExtensions =>
      _extensionMap.keys.toList(growable: false);

  static UploadValidationIssue? validate({
    required String rawTitle,
    required PickedLectureFile? file,
  }) {
    final trimmedTitle = rawTitle.trim();
    if (trimmedTitle.isEmpty || trimmedTitle.length > 200) {
      return UploadValidationIssue.titleRequired;
    }
    if (file == null) {
      return UploadValidationIssue.fileRequired;
    }
    if (!_extensionMap.containsKey(file.normalizedExtension)) {
      return UploadValidationIssue.unsupportedFileType;
    }
    if (file.sizeBytes <= 0 ||
        file.bytes.isEmpty ||
        file.sizeBytes > maxLectureUploadBytes ||
        file.bytes.length > maxLectureUploadBytes) {
      return UploadValidationIssue.fileTooLarge;
    }
    return null;
  }

  static ResolvedLectureUpload resolve({
    required String rawTitle,
    required PickedLectureFile file,
  }) {
    final mapping = _extensionMap[file.normalizedExtension];
    if (mapping == null) {
      throw ArgumentError.value(
        file.normalizedExtension,
        'extension',
        'Unsupported lecture file extension.',
      );
    }
    return ResolvedLectureUpload(
      title: rawTitle.trim(),
      sourceType: mapping.$1,
      contentType: mapping.$2,
      bytes: file.bytes,
    );
  }
}
