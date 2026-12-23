import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/core/widgets/usage_limit_notice.dart';
import 'package:study_coach/features/lectures/domain/upload_outcome.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// A file the student picked or recorded.
class _PickedFile {
  const new(this.name, this.sizeLabel, this.contentType, this.bytes);

  final String name;
  final String sizeLabel;
  final String contentType;
  final List<int> bytes;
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

enum _Stage { form, uploading, done, failed, limited }

class UploadScreen extends ConsumerStatefulWidget {
  const new({this.initialCourseId, super.key});

  final int? initialCourseId;

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _title = TextEditingController();
  SourceType _type = SourceType.pdf;
  _PickedFile? _file;
  int? _courseId;
  _Stage _stage = _Stage.form;
  double _progress = 0;
  int? _lectureId;
  UsageLimit? _limit;
  UploadOutcome _outcome = UploadOutcome.newLecture;
  Timer? _ticker;
  final AudioRecorder _recorder = AudioRecorder();
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  @override
  void dispose() {
    _title.dispose();
    _ticker?.cancel();
    _recordTimer?.cancel();
    unawaited(_recorder.dispose());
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

  Future<void> _toggleRecording() async {
    final l10n = AppLocalizations.of(context);
    if (_isRecording) {
      _recordTimer?.cancel();
      final path = await _recorder.stop();
      setState(() => _isRecording = false);
      if (path == null) {
        return;
      }
      final bytes = await File(path).readAsBytes();
      if (!mounted) {
        return;
      }
      final stamp = DateTime.now();
      setState(() {
        _type = SourceType.audio;
        _file = _PickedFile(
          'recording_${stamp.hour}${stamp.minute}.m4a',
          _sizeLabel(bytes.length),
          'audio/mp4',
          bytes,
        );
        if (_title.text.trim().isEmpty) {
          _title.text = l10n.recordedLectureTitle;
        }
      });
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        showAppSnack(context, l10n.micPermissionNeeded);
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/lecture_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(bitRate: 64000, sampleRate: 16000, numChannels: 1),
      path: path,
    );
    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
      _file = null;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _recordSeconds++);
      }
    });
  }

  Future<void> _upload(int courseId) async {
    final file = _file;
    if (file == null) {
      return;
    }
    setState(() {
      _stage = _Stage.uploading;
      _progress = 0;
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (mounted && _progress < 0.92) {
        setState(() => _progress += 0.03);
      }
    });
    try {
      final result = await ref
          .read(studyCoachApiProvider)
          .uploadLecture(
            courseId: courseId,
            title: _title.text.trim(),
            sourceType: _type.name,
            bytes: file.bytes,
            contentType: file.contentType,
          );
      await Future<void>.delayed(const Duration(milliseconds: 900));
      ref.invalidate(lecturesProvider(courseId));
      if (mounted) {
        setState(() {
          _progress = 1;
          _stage = _Stage.done;
          _lectureId = (result['lecture_id'] as num?)?.toInt();
          _outcome = UploadOutcome.fromResponse(result);
        });
      }
    } on Exception catch (error) {
      if (mounted) {
        final limit = UsageLimit.of(error);
        setState(() {
          _limit = limit;
          _stage = limit == null ? _Stage.failed : _Stage.limited;
        });
      }
    } finally {
      _ticker?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final courseId =
        _courseId ?? widget.initialCourseId ?? session.focusCourseId;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.uploadLecture),
          Expanded(
            child: switch (_stage) {
              _Stage.form => _buildForm(context, courseId),
              _Stage.uploading => _buildUploading(context),
              _Stage.done => _buildDone(context),
              _Stage.limited => _buildLimited(context),
              _Stage.failed => EmptyState(
                icon: Icons.cloud_off_rounded,
                title: l10n.uploadFailedTitle,
                body: l10n.uploadFailedBody,
                action: AppButton(
                  label: l10n.retry,
                  icon: Icons.refresh_rounded,
                  isExpanded: false,
                  onPressed: () => setState(() => _stage = _Stage.form),
                ),
              ),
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
    final canUpload = file != null && _title.text.trim().isNotEmpty;
    final types = <(SourceType, String, String)>[
      (SourceType.audio, l10n.typeAudio, 'mp3 · m4a · mp4'),
      (SourceType.slides, l10n.typeSlides, 'pptx'),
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
          label: _isRecording
              ? l10n.stopRecording(
                  '${_recordSeconds ~/ 60}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
                )
              : l10n.recordInApp,
          kind: _isRecording ? AppButtonKind.primary : AppButtonKind.ghost,
          icon: _isRecording
              ? Icons.stop_rounded
              : Icons.fiber_manual_record_rounded,
          onPressed: _toggleRecording,
        ),
        const SizedBox(height: 20),
        Text(l10n.file, style: textTheme.labelLarge),
        const SizedBox(height: 10),
        if (file == null)
          GlassCard(
            onTap: _isRecording ? null : _pickFile,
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
          )
        else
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
          initialValue: courseId,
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

  Widget _buildUploading(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final file = _file;
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconTile(icon: sourceIcon(_type)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(_title.text, style: textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Text(l10n.uploading, style: textTheme.labelLarge),
                  const Spacer(),
                  Text(percent(_progress), style: textTheme.labelLarge),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: _progress,
                minHeight: 6,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              const SizedBox(height: 8),
              Text(
                file?.name ?? '',
                textDirection: TextDirection.ltr,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        InfoBanner(text: l10n.uploadBackgroundNote),
      ],
    );
  }

  /// A fair-use limit stopped the upload: say which one and when it resets.
  Widget _buildLimited(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final limit = _limit;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
      children: <Widget>[
        if (limit != null) UsageLimitNotice(limit: limit),
        const SizedBox(height: 16),
        AppButton(
          label: l10n.usageLimitBack,
          icon: Icons.arrow_back_rounded,
          isExpanded: false,
          onPressed: () => setState(() => _stage = _Stage.form),
        ),
      ],
    );
  }

  Widget _buildDone(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lectureId = _lectureId;
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        EmptyState(
          icon: _outcome.isFromClassmate
              ? Icons.groups_rounded
              : Icons.check_rounded,
          title: switch (_outcome) {
            UploadOutcome.newLecture => l10n.uploadDoneTitle,
            UploadOutcome.sharedReady => l10n.uploadSharedReadyTitle,
            UploadOutcome.sharedProcessing => l10n.uploadSharedProcessingTitle,
            UploadOutcome.ownAgain => l10n.uploadOwnAgainTitle,
          },
          body: switch (_outcome) {
            UploadOutcome.newLecture => l10n.uploadDoneBody,
            UploadOutcome.sharedReady => l10n.uploadSharedReadyBody,
            UploadOutcome.sharedProcessing => l10n.uploadSharedProcessingBody,
            UploadOutcome.ownAgain => l10n.uploadOwnAgainBody,
          },
        ),
        if (lectureId != null) _UploadedLectureTile(lectureId: lectureId),
        const SizedBox(height: 24),
        AppButton(label: l10n.backToChat, onPressed: () => context.go('/')),
        const SizedBox(height: 12),
        AppButton(
          label: l10n.uploadAnother,
          kind: AppButtonKind.ghost,
          onPressed: () => setState(() {
            _stage = _Stage.form;
            _outcome = UploadOutcome.newLecture;
            _file = null;
            _title.clear();
          }),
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
