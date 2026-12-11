import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/lectures/data/api_lectures_repository.dart';
import 'package:study_coach/features/lectures/data/platform_lecture_file_picker.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/domain/lecture_file_picker.dart';
import 'package:study_coach/features/lectures/domain/lectures_repository.dart';

final Provider<LecturesRepository> lecturesRepositoryProvider =
    Provider<LecturesRepository>((ref) {
      final apiClient = ref.watch(apiClientProvider);
      return ApiLecturesRepository(apiClient: apiClient);
    });

final Provider<LectureFilePicker> lectureFilePickerProvider =
    Provider<LectureFilePicker>((ref) => const PlatformLectureFilePicker());

final Provider<Duration> lecturePollIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 4),
);

final FutureProviderFamily<List<LectureEntity>, int> courseLecturesProvider =
    FutureProvider.family<List<LectureEntity>, int>(
      (ref, courseId) async => await ref
          .watch(lecturesRepositoryProvider)
          .fetchCourseLectures(courseId),
      retry: (_, _) => null,
    );

final FutureProviderFamily<LectureEntity, int> lectureDetailProvider =
    FutureProvider.family<LectureEntity, int>(
      (ref, lectureId) async =>
          await ref.watch(lecturesRepositoryProvider).fetchLecture(lectureId),
      retry: (_, _) => null,
    );

final FutureProviderFamily<List<LectureChunkEntity>, int>
lectureChunksProvider = FutureProvider.family<List<LectureChunkEntity>, int>(
  (ref, lectureId) async =>
      await ref.watch(lecturesRepositoryProvider).fetchLectureChunks(lectureId),
  retry: (_, _) => null,
);

@immutable
class LectureUploadState {
  const LectureUploadState({
    this.pickedFile,
    this.validationIssue,
    this.isUploading = false,
    this.progressFraction = 0,
    this.apiError,
  });

  final PickedLectureFile? pickedFile;
  final UploadValidationIssue? validationIssue;
  final bool isUploading;
  final double progressFraction;
  final Object? apiError;

  int get progressPercent => (progressFraction * 100).round().clamp(0, 100);

  LectureUploadState copyWith({
    PickedLectureFile? pickedFile,
    bool clearPickedFile = false,
    UploadValidationIssue? validationIssue,
    bool clearValidationIssue = false,
    bool? isUploading,
    double? progressFraction,
    Object? apiError,
    bool clearApiError = false,
  }) {
    return LectureUploadState(
      pickedFile: clearPickedFile ? null : (pickedFile ?? this.pickedFile),
      validationIssue: clearValidationIssue
          ? null
          : (validationIssue ?? this.validationIssue),
      isUploading: isUploading ?? this.isUploading,
      progressFraction: progressFraction ?? this.progressFraction,
      apiError: clearApiError ? null : (apiError ?? this.apiError),
    );
  }
}

class LectureUploadController extends Notifier<LectureUploadState> {
  @override
  LectureUploadState build() => const LectureUploadState();

  Future<void> pickFile() async {
    final picker = ref.read(lectureFilePickerProvider);
    final file = await picker.pickLectureFile();
    if (file == null) {
      return;
    }
    state = state.copyWith(
      pickedFile: file,
      clearValidationIssue: true,
      clearApiError: true,
    );
  }

  Future<QueuedLectureEntity?> submit({
    required int courseId,
    required String rawTitle,
  }) async {
    final issue = LectureUploadValidator.validate(
      rawTitle: rawTitle,
      file: state.pickedFile,
    );
    if (issue != null) {
      state = state.copyWith(validationIssue: issue, clearApiError: true);
      return null;
    }

    final resolved = LectureUploadValidator.resolve(
      rawTitle: rawTitle,
      file: state.pickedFile!,
    );

    state = state.copyWith(
      isUploading: true,
      progressFraction: 0,
      clearValidationIssue: true,
      clearApiError: true,
    );

    try {
      final queued = await ref
          .read(lecturesRepositoryProvider)
          .uploadLecture(
            courseId: courseId,
            upload: resolved,
            onProgress: (sent, total) {
              if (total > 0) {
                state = state.copyWith(progressFraction: sent / total);
              }
            },
          );
      ref.invalidate(courseLecturesProvider(courseId));
      state = const LectureUploadState();
      return queued;
    } on Object catch (error) {
      state = state.copyWith(isUploading: false, apiError: error);
      return null;
    }
  }
}

final NotifierProvider<LectureUploadController, LectureUploadState>
lectureUploadControllerProvider =
    NotifierProvider<LectureUploadController, LectureUploadState>(
      LectureUploadController.new,
    );
