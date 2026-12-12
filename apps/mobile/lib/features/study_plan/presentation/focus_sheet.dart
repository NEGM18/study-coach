import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/study_plan/domain/models.dart';

/// A local study session. Closing the sheet ends the timer without recording
/// quiz answers or changing the server's mastery or plan.
Future<void> startFocus(
  BuildContext context,
  Activity activity,
  String topic,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FocusSheet(activity, topic),
  );
}

class _FocusSheet extends StatefulWidget {
  const new(this.activity, this.topic);
  final Activity activity;
  final String topic;
  @override
  State<_FocusSheet> createState() => _FocusSheetState();
}

class _FocusSheetState extends State<_FocusSheet> {
  late final Duration total = widget.activity.minutes > 0
      ? Duration(minutes: widget.activity.minutes)
      : Duration.zero;
  late Duration remaining = total;
  DateTime? deadline;
  Timer? ticker;
  late final AppLifecycleListener lifecycle;
  bool get running => deadline != null;
  bool get done => remaining == Duration.zero;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: syncTime);
    start();
  }

  void start() {
    ticker?.cancel();
    if (done) return;
    deadline = DateTime.now().add(remaining);
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => syncTime());
  }

  // Timer callbacks can be delayed while the device is asleep.
  void syncTime() {
    final target = deadline;
    if (target == null) return;
    final now = DateTime.now();
    final left = target.difference(now);
    // Rebase after a clock rollback so the timer never gains minutes or stalls.
    if (left > remaining) {
      deadline = now.add(remaining);
      return;
    }
    setState(() {
      remaining = left.isNegative ? Duration.zero : left;
      if (done) pause();
    });
  }

  void pause() {
    ticker?.cancel();
    deadline = null;
  }

  void toggle() {
    if (running) {
      syncTime();
      setState(pause);
    } else {
      setState(start);
    }
  }

  void reset() {
    setState(() {
      remaining = total;
      start();
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    final prompt = switch (widget.activity.action) {
      'review' => t.focusReview,
      'practice' => t.focusPractice,
      _ => t.focusAssess,
    };
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final instructions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          widget.topic,
          style: context.fonts.headlineMedium,
          textAlign: wide ? TextAlign.start : TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          prompt,
          style: context.fonts.bodyMedium,
          textAlign: wide ? TextAlign.start : TextAlign.center,
        ),
      ],
    );
    final dial = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: wide ? 146 : 190),
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: CircularProgressIndicator(
                strokeWidth: 10,
                strokeCap: StrokeCap.round,
                value: done
                    ? 0
                    : remaining.inMilliseconds / total.inMilliseconds,
                backgroundColor: context.colors.surfaceContainerHighest,
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$minutes:$rest',
                    textDirection: TextDirection.ltr,
                    style: context.fonts.headlineLarge?.copyWith(
                      fontSize: 40,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 4, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wide)
              Row(
                children: [
                  Expanded(child: instructions),
                  const SizedBox(width: 24),
                  dial,
                ],
              )
            else ...[
              instructions,
              const SizedBox(height: 28),
              dial,
            ],
            SizedBox(height: wide ? 18 : 28),
            if (done)
              Semantics(
                liveRegion: true,
                child: Text(t.focusDone, style: context.fonts.titleLarge),
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: toggle,
                  icon: Icon(
                    running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(running ? t.focusPause : t.focusContinue),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              children: [
                TextButton.icon(
                  onPressed: reset,
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(t.focusReset),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t.focusClose),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
