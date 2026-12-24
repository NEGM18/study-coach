import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/course_membership.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/core/widgets/usage_limit_notice.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/data/slide_photos_pdf.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/features/lectures/presentation/recording_controller.dart';
import 'package:study_coach/features/lectures/presentation/upload_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// A file the student picked or recorded.
class _PickedFile {
  const new(
    this.name,
    this.sizeLabel,
    this.contentType,
    this.bytes, {
    this.recordingPath,
  });

  final String name;
  final String sizeLabel;
  final String contentType;
  final List<int> bytes;

  /// Set for a lecture recorded in the app; the phone's copy is deleted once
  /// the upload succeeds.
  final String? recordingPath;
}

/// Extensions the picker offers per lecture type; video counts as a recording.
const Map<SourceType, List<String>> _extensions = <SourceType, List<String>>{
  SourceType.audio: <String>[
    'm4a',
    'mp3',
    'wav',
    'aac',
    'ogg',
    'flac',
    'mp4',
    'mov',
    'webm',
    '3gp',
  ],
  SourceType.slides: <String>['pptx', 'ppt', 'pdf'],
  SourceType.pdf: <String>['pdf'],
};

const Map<String, String> _contentTypes = <String, String>{
  'm4a': 'audio/mp4',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'aac': 'audio/aac',
  'ogg': 'audio/ogg',
  'flac': 'audio/flac',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'webm': 'video/webm',
  '3gp': 'video/3gpp',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'ppt': 'application/vnd.ms-powerpoint',
  'pdf': 'application/pdf',
};

const int _maxUploadBytes = 50 * 1000 * 1000;

String _sizeLabel(int bytes) => bytes >= 1000 * 1000
    ? '${(bytes / 1000000).toStringAsFixed(1)} MB'
    : '${(bytes / 1000).ceil()} KB';

SourceType _sourceType(String name) => SourceType.values.firstWhere(
  (type) => type.name == name,
  orElse: () => SourceType.pdf,
);

class UploadScreen extends ConsumerStatefulWidget {
  const new({this.initialCourseId, this.recordingPath, super.key});

  final int? initialCourseId;

  /// A lecture recorded in the app, sent the same way as a picked file.
  final String? recordingPath;

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _title = TextEditingController();
  SourceType _type = SourceType.pdf;
  _PickedFile? _file;
  int? _courseId;
  bool _isBuildingPhotos = false;
  bool _isJoining = false;

  @override
  void initState() {
    super.initState();
    final path = widget.recordingPath;
    if (path != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_loadRecording(path)),
      );
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final l10n = AppLocalizations.of(context);
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _extensions[_type],
    );
    if (picked.isEmpty || !mounted) {
      return;
    }
    final file = picked.first;
    final extension = (file.extension ?? '')
        .replaceFirst('.', '')
        .toLowerCase();
    final contentType = _contentTypes[extension];
    if (contentType == null) {
      showAppSnack(context, l10n.uploadUnsupported);
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted) {
      return;
    }
    if (bytes.length > _maxUploadBytes) {
      showAppSnack(context, l10n.maxSize(50));
      return;
    }
    setState(() {
      _file = _PickedFile(
        file.name,
        _sizeLabel(bytes.length),
        contentType,
        bytes,
      );
      if (_title.text.trim().isEmpty) {
        _title.text = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      }
    });
  }

  /// Picks photos of slides, in slide order, and turns them into one PDF
  /// (one photo per page) that uploads as a slides lecture.
  Future<void> _pickPhotos() async {
    final l10n = AppLocalizations.of(context);
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty || !mounted) {
      return;
    }
    if (picked.length > maxSlidePhotos) {
      showAppSnack(context, l10n.slidePhotosTooMany(maxSlidePhotos));
      return;
    }
    setState(() => _isBuildingPhotos = true);
    final images = <PdfImage>[];
    for (final photo in picked) {
      final image = await slidePhotoImage(await photo.readAsBytes());
      if (image != null) images.add(image);
    }
    if (!mounted) {
      return;
    }
    setState(() => _isBuildingPhotos = false);
    if (images.isEmpty) {
      showAppSnack(context, l10n.slidePhotosUnreadable);
      return;
    }
    final pdf = buildImagePdf(images);
    if (pdf.length > _maxUploadBytes) {
      showAppSnack(context, l10n.maxSize(50));
      return;
    }
    setState(() {
      _type = SourceType.slides;
      _file = _PickedFile(
        l10n.slidePhotosName(images.length),
        _sizeLabel(pdf.length),
        'application/pdf',
        pdf,
      );
      if (_title.text.trim().isEmpty) {
        _title.text = l10n.slidePhotosTitle;
      }
    });
    if (images.length < picked.length) {
      showAppSnack(
        context,
        l10n.slidePhotosSkipped(picked.length - images.length),
      );
    }
  }

  /// Picks a lecture recorded on the record screen.
  Future<void> _loadRecording(String path) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final store = ref.read(recordingStoreProvider);
    final List<int> bytes;
    try {
      bytes = await store.read(path);
    } on Exception {
      if (mounted) {
        showAppSnack(context, l10n.recordFailed);
      }
      return;
    }
    if (!mounted || bytes.isEmpty) {
      return;
    }
    if (bytes.length > _maxUploadBytes) {
      showAppSnack(context, l10n.maxSize(50));
      return;
    }
    final fileName = path.split(RegExp(r'[/\\]')).last;
    final recordedAt = parseRecordingFileName(fileName)?.$2;
    setState(() {
      _type = SourceType.audio;
      _file = _PickedFile(
        fileName,
        _sizeLabel(bytes.length),
        recordingContentType,
        bytes,
        recordingPath: path,
      );
      if (_title.text.trim().isEmpty) {
        _title.text = recordedAt == null
            ? l10n.recordedLectureTitle
            : '${l10n.recordedLectureTitle} · '
                  '${intl.DateFormat.MMMd(locale).add_jm().format(recordedAt)}';
      }
    });
  }

  /// Opens the record screen, or goes back to the recording in progress.
  void _openRecorder(int courseId) {
    unawaited(context.push('/record?course=$courseId'));
  }

  /// Hands the file to the app-wide upload, which keeps going when the
  /// student leaves this screen.
  Future<void> _upload(int courseId) async {
    final file = _file;
    if (file == null) {
      return;
    }
    await ref
        .read(uploadControllerProvider.notifier)
        .start(
          courseId: courseId,
          title: _title.text.trim(),
          sourceType: _type.name,
          contentType: file.contentType,
          fileName: file.name,
          bytes: file.bytes,
          recordingPath: file.recordingPath,
        );
  }

  /// Joins the course the server refused the upload for, then sends it again.
  /// When the file is no longer on this screen, the form opens to pick it.
  Future<void> _joinAndRetry(int courseId) async {
    setState(() => _isJoining = true);
    final isJoined = await ref.read(courseMembershipProvider).join(courseId);
    if (!mounted) {
      return;
    }
    setState(() => _isJoining = false);
    if (!isJoined) {
      showAppSnack(context, AppLocalizations.of(context).uploadJoinFailed);
      return;
    }
    ref.read(uploadControllerProvider.notifier).dismiss();
    await _upload(courseId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final courseId =
        _courseId ?? widget.initialCourseId ?? session.focusCourseId;
    final task = ref.watch(uploadControllerProvider);
    final uploads = ref.read(uploadControllerProvider.notifier);
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.uploadLecture),
          Expanded(
            child: switch (task?.phase) {
              null || UploadPhase.cancelled => _buildForm(context, courseId),
              UploadPhase.sending ||
              UploadPhase.waitingForNetwork ||
              UploadPhase.finishing => UploadProgressView(
                task: task!,
                onRetry: uploads.retryNow,
                onBack: () => context.go('/'),
                onCancel: () async {
                  await uploads.cancel();
                  if (context.mounted) {
                    showAppSnack(context, l10n.uploadCancelled);
                  }
                },
              ),
              UploadPhase.done => _buildDone(context, task!),
              UploadPhase.limited => _buildLimited(context, task!),
              UploadPhase.failed => _buildFailed(context, task!),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, int courseId) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final selected = ref.watch(sessionProvider).selectedCourseIds;
    final isArabic = isArabicContext(context);
    final file = _file;
    final recording = ref.watch(recordingControllerProvider);
    // A recording can belong to a course the student isn't in (any more);
    // the menu is then empty instead of failing on an unknown value.
    final hasCourse =
        selected.contains(courseId) &&
        courses.any((course) => course.id == courseId);
    final canUpload = file != null && _title.text.trim().isNotEmpty;
    final types = <(SourceType, String, String)>[
      (SourceType.audio, l10n.typeAudio, 'mp3 · m4a · mp4'),
      (SourceType.slides, l10n.typeSlides, 'pptx · jpg'),
      (SourceType.pdf, l10n.typePdf, 'pdf'),
    ];
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
      children: <Widget>[
        Text(l10n.lectureType, style: textTheme.labelLarge),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            for (final (type, label, hint) in types) ...<Widget>[
              Expanded(
                child: GlassCard(
                  borderColor: _type == type ? AppColors.primary : null,
                  color: _type == type ? const Color(0x268B5CF6) : null,
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
                  onTap: () => setState(() {
                    _type = type;
                    _file = null;
                  }),
                  child: Column(
                    children: <Widget>[
                      Icon(sourceIcon(type), color: AppColors.accent),
                      const SizedBox(height: 6),
                      Text(label, style: textTheme.labelLarge),
                      Text(
                        hint,
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (type != SourceType.pdf) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 12),
        AppButton(
          label: recording.isActive
              ? l10n.recordingOngoing(formatElapsed(recording.elapsed))
              : l10n.recordInApp,
          kind: recording.isActive
              ? AppButtonKind.primary
              : AppButtonKind.ghost,
          icon: recording.isActive
              ? Icons.graphic_eq_rounded
              : Icons.fiber_manual_record_rounded,
          onPressed: () => _openRecorder(courseId),
        ),
        const SizedBox(height: 20),
        Text(l10n.file, style: textTheme.labelLarge),
        const SizedBox(height: 10),
        if (file == null)
          GlassCard(
            onTap: _pickFile,
            padding: const EdgeInsetsDirectional.all(22),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.folder_open_rounded,
                  color: AppColors.accent,
                  size: 30,
                ),
                const SizedBox(height: 8),
                Text(l10n.chooseFile, style: textTheme.labelLarge),
                Text(
                  l10n.maxSize(50),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        if (file == null && _type == SourceType.slides) ...<Widget>[
          const SizedBox(height: 10),
          GlassCard(
            onTap: _isBuildingPhotos ? null : _pickPhotos,
            padding: const EdgeInsetsDirectional.all(18),
            child: Column(
              children: <Widget>[
                if (_isBuildingPhotos)
                  const SizedBox.square(
                    dimension: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                else
                  const Icon(
                    Icons.photo_library_rounded,
                    color: AppColors.accent,
                    size: 28,
                  ),
                const SizedBox(height: 8),
                Text(l10n.slidePhotos, style: textTheme.labelLarge),
                Text(
                  l10n.slidePhotosHint(maxSlidePhotos),
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (file != null)
          GlassCard(
            child: Row(
              children: <Widget>[
                IconTile(icon: sourceIcon(_type)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        file.name,
                        style: textTheme.labelLarge,
                        textDirection: TextDirection.ltr,
                      ),
                      Text(
                        file.sizeLabel,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                RoundIconButton(
                  icon: Icons.close_rounded,
                  size: 38,
                  onPressed: () => setState(() => _file = null),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Text('${l10n.courseLabel} *', style: textTheme.labelLarge),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          key: ValueKey<int?>(hasCourse ? courseId : null),
          initialValue: hasCourse ? courseId : null,
          dropdownColor: AppColors.sheet,
          borderRadius: BorderRadius.circular(AppRadius.md),
          items: <DropdownMenuItem<int>>[
            for (final course in courses)
              if (selected.contains(course.id))
                DropdownMenuItem<int>(
                  value: course.id,
                  child: Text(course.displayName(isArabic: isArabic)),
                ),
          ],
          onChanged: (value) => setState(() => _courseId = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.menu_book_rounded),
          ),
        ),
        const SizedBox(height: 20),
        Text('${l10n.lectureTitle} *', style: textTheme.labelLarge),
        const SizedBox(height: 10),
        TextField(
          controller: _title,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: l10n.lectureTitleHint),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: l10n.uploadLectureCta,
          icon: Icons.upload_rounded,
          onPressed: canUpload ? () => _upload(courseId) : null,
        ),
      ],
    );
  }

  /// The server refused the upload: say whether it was the course or the file.
  Widget _buildFailed(BuildContext context, UploadTask task) {
    final l10n = AppLocalizations.of(context);
    final uploads = ref.read(uploadControllerProvider.notifier);
    final isMembershipMissing = task.isMembershipMissing;
    return EmptyState(
      icon: isMembershipMissing
          ? Icons.menu_book_rounded
          : Icons.cloud_off_rounded,
      title: l10n.uploadFailedTitle,
      body: isMembershipMissing
          ? l10n.uploadNotMemberBody
          : l10n.uploadRefusedBody,
      action: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (isMembershipMissing) ...<Widget>[
            AppButton(
              label: l10n.uploadJoinAndSend,
              icon: Icons.upload_rounded,
              isExpanded: false,
              isLoading: _isJoining,
              onPressed: () => _joinAndRetry(task.courseId),
            ),
            const SizedBox(height: 10),
          ],
          AppButton(
            label: isMembershipMissing ? l10n.uploadPickCourse : l10n.retry,
            kind: isMembershipMissing
                ? AppButtonKind.ghost
                : AppButtonKind.primary,
            icon: isMembershipMissing ? null : Icons.refresh_rounded,
            isExpanded: false,
            onPressed: _isJoining ? null : uploads.dismiss,
          ),
        ],
      ),
    );
  }

  /// A fair-use limit stopped the upload: say which one and when it resets.
  Widget _buildLimited(BuildContext context, UploadTask task) {
    final l10n = AppLocalizations.of(context);
    final limit = task.limit;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
      children: <Widget>[
        if (limit != null) UsageLimitNotice(limit: limit),
        const SizedBox(height: 16),
        AppButton(
          label: l10n.usageLimitBack,
          icon: Icons.arrow_back_rounded,
          isExpanded: false,
          onPressed: ref.read(uploadControllerProvider.notifier).dismiss,
        ),
      ],
    );
  }

  Widget _buildDone(BuildContext context, UploadTask task) {
    final l10n = AppLocalizations.of(context);
    final lectureId = task.lectureId;
    final outcome = task.outcome ?? UploadOutcome.newLecture;
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        EmptyState(
          icon: outcome.isFromClassmate
              ? Icons.groups_rounded
              : Icons.check_rounded,
          title: switch (outcome) {
            UploadOutcome.newLecture => l10n.uploadDoneTitle,
            UploadOutcome.sharedReady => l10n.uploadSharedReadyTitle,
            UploadOutcome.sharedProcessing => l10n.uploadSharedProcessingTitle,
            UploadOutcome.ownAgain => l10n.uploadOwnAgainTitle,
          },
          body: switch (outcome) {
            UploadOutcome.newLecture => l10n.uploadDoneBody,
            UploadOutcome.sharedReady => l10n.uploadSharedReadyBody,
            UploadOutcome.sharedProcessing => l10n.uploadSharedProcessingBody,
            UploadOutcome.ownAgain => l10n.uploadOwnAgainBody,
          },
        ),
        if (lectureId != null) _UploadedLectureTile(lectureId: lectureId),
        const SizedBox(height: 24),
        AppButton(
          label: l10n.backToChat,
          onPressed: () {
            ref.read(uploadControllerProvider.notifier).dismiss();
            context.go('/');
          },
        ),
        const SizedBox(height: 12),
        AppButton(
          label: l10n.uploadAnother,
          kind: AppButtonKind.ghost,
          onPressed: () {
            ref.read(uploadControllerProvider.notifier).dismiss();
            setState(() {
              _file = null;
              _title.clear();
            });
          },
        ),
      ],
    );
  }
}

/// Real upload progress from bytes sent, with cancel. Also says when it
/// waits for a connection and when the server is joining the parts.
class UploadProgressView extends StatelessWidget {
  const new({
    required this.task,
    required this.onCancel,
    this.onRetry,
    this.onBack,
    super.key,
  });

  final UploadTask task;
  final VoidCallback onCancel;

  /// Tries a waiting upload now instead of after its wait.
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  static String _left(AppLocalizations l10n, Duration? left) {
    if (left == null) {
      return '';
    }
    return left.inSeconds < 60
        ? ' · ${l10n.uploadSecondsLeft('${left.inSeconds}')}'
        : ' · ${l10n.uploadMinutesLeft('${(left.inSeconds / 60).ceil()}')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isWaiting = task.phase == UploadPhase.waitingForNetwork;
    final status = switch (task.phase) {
      UploadPhase.waitingForNetwork => l10n.uploadWaitingNetwork,
      UploadPhase.finishing => l10n.uploadFinishing,
      _ => l10n.uploading,
    };
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconTile(
                    icon: isWaiting
                        ? Icons.wifi_off_rounded
                        : sourceIcon(_sourceType(task.sourceType)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(task.title, style: textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(child: Text(status, style: textTheme.labelLarge)),
                  const SizedBox(width: 8),
                  Text(
                    isWaiting
                        ? l10n.uploadStoppedAt(percent(task.progress))
                        : percent(task.progress),
                    style: textTheme.labelLarge?.copyWith(
                      color: isWaiting ? AppColors.warning : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: task.phase == UploadPhase.finishing
                    ? null
                    : task.progress,
                minHeight: 6,
                color: isWaiting ? AppColors.textMuted : null,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      task.fileName,
                      textDirection: TextDirection.ltr,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  Text(
                    l10n.uploadSentOf(
                          _sizeLabel(task.sentBytes),
                          _sizeLabel(task.totalBytes),
                        ) +
                        _left(l10n, task.timeLeft),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        InfoBanner(text: l10n.uploadKeepsGoing),
        const SizedBox(height: 16),
        if (isWaiting && onRetry != null) ...<Widget>[
          AppButton(
            label: l10n.retry,
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
          const SizedBox(height: 12),
        ],
        if (task.phase != UploadPhase.finishing) ...<Widget>[
          AppButton(
            label: l10n.uploadCancel,
            kind: AppButtonKind.danger,
            icon: Icons.close_rounded,
            onPressed: onCancel,
          ),
          const SizedBox(height: 12),
        ],
        if (onBack != null)
          AppButton(
            label: l10n.backToChat,
            kind: AppButtonKind.ghost,
            onPressed: onBack,
          ),
      ],
    );
  }
}

/// Polls the new lecture so its status moves pending → processing → ready.
class _UploadedLectureTile extends ConsumerStatefulWidget {
  const new({required this.lectureId});

  final int lectureId;

  @override
  ConsumerState<_UploadedLectureTile> createState() =>
      _UploadedLectureTileState();
}

class _UploadedLectureTileState extends ConsumerState<_UploadedLectureTile> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      final current = ref.read(lectureProvider(widget.lectureId)).value;
      if (current?.status == LectureStatus.done) {
        _poll?.cancel();
        return;
      }
      ref.invalidate(lectureProvider(widget.lectureId));
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lecture = ref.watch(lectureProvider(widget.lectureId)).value;
    if (lecture == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return GlassCard(
      onTap: () => context.push('/lectures/${lecture.id}'),
      child: Row(
        children: <Widget>[
          IconTile(icon: sourceIcon(lecture.sourceType)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  lecture.displayTitle(isArabic: isArabicContext(context)),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  sourceLabel(l10n, lecture.sourceType),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          LectureStatusPill(status: lecture.status),
        ],
      ),
    );
  }
}
