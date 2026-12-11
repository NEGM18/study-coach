import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/lectures/domain/lecture_entities.dart';
import 'package:study_coach/features/lectures/presentation/lectures_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class LectureUploadScreen extends ConsumerStatefulWidget {
  const LectureUploadScreen({required this.courseId, super.key});

  final int courseId;

  @override
  ConsumerState<LectureUploadScreen> createState() =>
      _LectureUploadScreenState();
}

class _LectureUploadScreenState extends ConsumerState<LectureUploadScreen> {
  final TextEditingController _titleController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String _localizeValidation(
    UploadValidationIssue issue,
    AppLocalizations l10n,
  ) {
    return switch (issue) {
      UploadValidationIssue.titleRequired => l10n.lecturesTitleRequiredError,
      UploadValidationIssue.fileRequired => l10n.lecturesNoFileSelectedError,
      UploadValidationIssue.unsupportedFileType =>
        l10n.coreErrorUnsupportedMedia,
      UploadValidationIssue.fileTooLarge => l10n.coreErrorPayloadTooLarge,
    };
  }

  Future<void> _submitUpload() async {
    final queued = await ref
        .read(lectureUploadControllerProvider.notifier)
        .submit(courseId: widget.courseId, rawTitle: _titleController.text);
    if (queued != null && mounted) {
      context.go('/courses/${widget.courseId}/lectures/${queued.lectureId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final uploadState = ref.watch(lectureUploadControllerProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.lecturesUploadTitle),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(20),
          child: Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    key: const Key('upload_title_field'),
                    controller: _titleController,
                    enabled: !uploadState.isUploading,
                    maxLength: 200,
                    decoration: InputDecoration(
                      labelText: l10n.lecturesTitleLabel,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('upload_pick_file_button'),
                    onPressed: uploadState.isUploading
                        ? null
                        : () => ref
                              .read(lectureUploadControllerProvider.notifier)
                              .pickFile(),
                    icon: const Icon(Icons.attach_file),
                    label: Text(l10n.lecturesPickFileButton),
                  ),
                  const SizedBox(height: 10),
                  if (uploadState.pickedFile != null) ...<Widget>[
                    Text(
                      l10n.lecturesSelectedFileLabel(
                        uploadState.pickedFile!.name,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    l10n.lecturesSupportedFormatsHint,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (uploadState.validationIssue != null) ...<Widget>[
                    const SizedBox(height: 14),
                    Text(
                      _localizeValidation(uploadState.validationIssue!, l10n),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  if (uploadState.apiError != null) ...<Widget>[
                    const SizedBox(height: 14),
                    Text(
                      localizeApiError(uploadState.apiError!, l10n),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  if (uploadState.isUploading) ...<Widget>[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: uploadState.progressFraction > 0
                          ? uploadState.progressFraction
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.lecturesUploadingProgress(
                        uploadState.progressPercent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('upload_submit_button'),
                    onPressed: uploadState.isUploading ? null : _submitUpload,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(l10n.lecturesSubmitUploadButton),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
