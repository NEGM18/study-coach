import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/mic_permission.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/lectures/data/lecture_recorder.dart';
import 'package:study_coach/features/lectures/domain/lecture_recording.dart';
import 'package:study_coach/features/lectures/presentation/recording_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The upload screen with a saved recording already picked, so it goes the
/// same way as a file chosen from the phone.
String uploadRouteFor(SavedRecording recording) =>
    '/upload?course=${recording.courseId}'
    '&recording=${Uri.encodeQueryComponent(recording.path)}';

String _sizeLabel(int bytes) => bytes >= 1000 * 1000
    ? '${(bytes / 1000000).toStringAsFixed(1)} MB'
    : '${(bytes / 1000).ceil()} KB';

/// Record a lecture in class: start, pause, resume, stop, with a timer and a
/// level meter. The file stays on the phone until it is sent for processing.
class RecordScreen extends ConsumerStatefulWidget {
  const new({this.initialCourseId, super.key});

  final int? initialCourseId;

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  int? _courseId;

  RecordingController get _controller =>
      ref.read(recordingControllerProvider.notifier);

  Future<void> _start(int? courseId) async {
    final l10n = AppLocalizations.of(context);
    if (courseId == null) {
      showAppSnack(context, l10n.recordNeedsCourse);
      return;
    }
    final notice = RecordingNotice(
      channelName: l10n.recordNoticeChannel,
      title: l10n.recordNoticeTitle,
      body: l10n.recordNoticeBody,
    );
    if (!await explainMicOnce(context, MicUse.record)) {
      return;
    }
    await _controller.start(courseId, notice: notice);
    final isDenied =
        ref.read(recordingControllerProvider).issue ==
        RecordingIssue.noPermission;
    if (isDenied && mounted && await showMicDenied(context, MicUse.record)) {
      await _controller.start(courseId, notice: notice);
    }
  }

  Future<bool> _confirmDelete() async {
    final l10n = AppLocalizations.of(context);
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.sheet,
        title: Text(l10n.recordDeleteConfirmTitle),
        content: Text(l10n.recordDeleteConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              l10n.recordDelete,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    return isConfirmed ?? false;
  }

  Future<void> _deleteCurrent() async {
    if (await _confirmDelete()) {
      await _controller.discard();
    }
  }

  Future<void> _deleteSaved(SavedRecording recording) async {
    if (!await _confirmDelete()) {
      return;
    }
    await ref.read(recordingStoreProvider).delete(recording.path);
    if (ref.read(recordingControllerProvider).saved?.path == recording.path) {
      _controller.reset();
    }
    ref.invalidate(savedRecordingsProvider);
  }

  void _send(SavedRecording recording) {
    _controller.reset();
    unawaited(context.push(uploadRouteFor(recording)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recording = ref.watch(recordingControllerProvider);
    final session = ref.watch(sessionProvider);
    final courseId =
        recording.courseId ??
        _courseId ??
        widget.initialCourseId ??
        session.focusCourseId;
    final saved = ref.watch(savedRecordingsProvider).value ?? const [];
    final others = saved
        .where((item) => item.path != recording.saved?.path)
        .toList();
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.recordLectureTitle),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
              children: <Widget>[
                _CoursePicker(
                  courseId: courseId,
                  isLocked: recording.phase != RecordingPhase.idle,
                  onChanged: (value) => setState(() => _courseId = value),
                ),
                const SizedBox(height: 16),
                _RecorderCard(state: recording),
                const SizedBox(height: 16),
                ..._controls(context, recording, courseId),
                const SizedBox(height: 16),
                ..._notes(l10n, recording),
                if (others.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 24),
                  SectionTitle(l10n.recordSavedListTitle),
                  const SizedBox(height: 10),
                  for (final item in others)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 10),
                      child: _SavedRecordingTile(
                        recording: item,
                        onSend: recording.isActive ? null : () => _send(item),
                        onDelete: () => _deleteSaved(item),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _controls(
    BuildContext context,
    RecordingState recording,
    int? courseId,
  ) {
    final l10n = AppLocalizations.of(context);
    switch (recording.phase) {
      case RecordingPhase.idle:
      case RecordingPhase.starting:
        return <Widget>[
          AppButton(
            label: l10n.recordStart,
            icon: Icons.fiber_manual_record_rounded,
            isLoading: recording.phase == RecordingPhase.starting,
            onPressed: () => _start(courseId),
          ),
        ];
      case RecordingPhase.recording:
      case RecordingPhase.paused:
        final isPaused = recording.phase == RecordingPhase.paused;
        return <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: isPaused ? l10n.recordResume : l10n.recordPauseAction,
                  kind: AppButtonKind.ghost,
                  icon: isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  onPressed: isPaused ? _controller.resume : _controller.pause,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  label: l10n.recordStop,
                  icon: Icons.stop_rounded,
                  onPressed: _controller.stop,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.recordDelete,
            kind: AppButtonKind.text,
            onPressed: _deleteCurrent,
          ),
        ];
      case RecordingPhase.saved:
        final saved = recording.saved;
        return <Widget>[
          if (saved != null)
            AppButton(
              label: l10n.recordSend,
              icon: Icons.upload_rounded,
              onPressed: () => _send(saved),
            ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.recordAnother,
            kind: AppButtonKind.ghost,
            icon: Icons.fiber_manual_record_rounded,
            onPressed: _controller.reset,
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.recordDelete,
            kind: AppButtonKind.text,
            onPressed: _deleteCurrent,
          ),
        ];
    }
  }

  List<Widget> _notes(AppLocalizations l10n, RecordingState recording) {
    final issue = switch (recording.issue) {
      RecordingIssue.none => null,
      RecordingIssue.noPermission => l10n.micPermissionNeeded,
      RecordingIssue.failed => l10n.recordFailed,
      RecordingIssue.reachedLimit => l10n.recordLimitReached,
      RecordingIssue.interrupted => l10n.recordInterrupted,
    };
    return <Widget>[
      if (issue != null) ...<Widget>[
        InfoBanner(
          text: issue,
          color: recording.issue == RecordingIssue.failed
              ? AppColors.danger
              : AppColors.warning,
          icon: Icons.error_outline_rounded,
        ),
        const SizedBox(height: 10),
      ],
      if (recording.isNearLimit) ...<Widget>[
        InfoBanner(
          text: l10n.recordTimeLeft((recording.secondsLeft / 60).ceil()),
          color: AppColors.warning,
          icon: Icons.timer_outlined,
        ),
        const SizedBox(height: 10),
      ],
      if (recording.phase != RecordingPhase.saved) ...<Widget>[
        InfoBanner(text: l10n.recordScreenOffNote),
        const SizedBox(height: 10),
        InfoBanner(
          text: l10n.recordAskFirstNote,
          icon: Icons.record_voice_over_outlined,
        ),
      ],
    ];
  }
}

class _CoursePicker extends ConsumerWidget {
  const new({
    required this.courseId,
    required this.isLocked,
    required this.onChanged,
  });

  final int? courseId;
  final bool isLocked;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final selected = ref.watch(sessionProvider).selectedCourseIds;
    final isArabic = isArabicContext(context);
    final items = <DropdownMenuItem<int>>[
      for (final course in courses)
        if (selected.contains(course.id))
          DropdownMenuItem<int>(
            value: course.id,
            child: Text(course.displayName(isArabic: isArabic)),
          ),
    ];
    final hasCourse = items.any((item) => item.value == courseId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${l10n.courseLabel} *',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          key: ValueKey<int?>(hasCourse ? courseId : null),
          initialValue: hasCourse ? courseId : null,
          dropdownColor: AppColors.sheet,
          borderRadius: BorderRadius.circular(AppRadius.md),
          items: items,
          onChanged: isLocked ? null : onChanged,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.menu_book_rounded),
          ),
        ),
      ],
    );
  }
}

/// Timer, status and level meter.
class _RecorderCard extends StatelessWidget {
  const new({required this.state});

  final RecordingState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final (status, color) = switch (state.phase) {
      RecordingPhase.idle ||
      RecordingPhase.starting => (l10n.recordStatusIdle, AppColors.textMuted),
      RecordingPhase.recording => (
        l10n.recordStatusRecording,
        AppColors.danger,
      ),
      RecordingPhase.paused => (l10n.recordStatusPaused, AppColors.warning),
      RecordingPhase.saved => (l10n.recordStatusSaved, AppColors.success),
    };
    final saved = state.saved;
    return GlassCard(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 20,
        vertical: 24,
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.circle, size: 10, color: color),
              const SizedBox(width: 8),
              Text(status, style: textTheme.labelLarge?.copyWith(color: color)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatElapsed(state.elapsed),
            textDirection: TextDirection.ltr,
            style: textTheme.displaySmall?.copyWith(
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            label: l10n.recordLevelLabel,
            value: percent(state.level),
            child: LevelMeter(levels: state.levels),
          ),
          if (saved != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              '${saved.fileName} · ${_sizeLabel(saved.bytes)}',
              textDirection: TextDirection.ltr,
              style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bars for the last few microphone levels, newest at the end.
class LevelMeter extends StatelessWidget {
  const new({required this.levels, super.key});

  final List<double> levels;

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final padded = <double>[
      for (var i = levels.length; i < recordingLevelHistory; i++) 0,
      ...levels,
    ];
    return SizedBox(
      height: height,
      child: Row(
        children: <Widget>[
          for (final level in padded)
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  height: 4 + level * (height - 4),
                  decoration: BoxDecoration(
                    color: level > 0 ? AppColors.accent : AppColors.glassBorder,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SavedRecordingTile extends ConsumerWidget {
  const new({
    required this.recording,
    required this.onSend,
    required this.onDelete,
  });

  final SavedRecording recording;
  final VoidCallback? onSend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isArabic = isArabicContext(context);
    final course = (ref.watch(coursesProvider).value ?? const <Course>[])
        .where((item) => item.id == recording.courseId)
        .firstOrNull;
    final when = intl.DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).add_jm().format(recording.recordedAt);
    return GlassCard(
      child: Row(
        children: <Widget>[
          const IconTile(icon: Icons.mic_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  course?.displayName(isArabic: isArabic) ??
                      l10n.recordedLectureTitle,
                  style: textTheme.labelLarge,
                ),
                Text(
                  '$when · ${_sizeLabel(recording.bytes)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          RoundIconButton(
            icon: Icons.delete_outline_rounded,
            size: 38,
            tooltip: l10n.recordDelete,
            onPressed: onDelete,
          ),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: Icons.upload_rounded,
            size: 38,
            tooltip: l10n.recordSend,
            onPressed: onSend,
          ),
        ],
      ),
    );
  }
}
