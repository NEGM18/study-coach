import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/study_plan/data/plan.dart';
import 'package:study_coach/features/study_plan/domain/models.dart';
import 'package:study_coach/features/study_plan/presentation/focus_sheet.dart';

export 'package:study_coach/features/study_plan/presentation/focus_sheet.dart'
    show startFocus;

class PlanScreen extends ConsumerStatefulWidget {
  const new(this.course, this.topics, {required this.afterQuiz, super.key});
  final int course;
  final List<Topic> topics;
  final bool afterQuiz;
  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    // Quiz grading is synchronous but the worker replans asynchronously.
    if (widget.afterQuiz) {
      timer = Timer.periodic(const Duration(seconds: 4), (t) {
        ref.invalidate(planProvider(widget.course));
        if (t.tick >= 6) {
          t.cancel();
          setState(() => timer = null);
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = planProvider(widget.course);
    final t = context.t;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(provider);
        await ref
            .read(provider.future)
            .then<void>((_) {}, onError: (Object _) {});
      },
      child: ListView(
        padding: gutters,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(t.today, style: context.fonts.headlineMedium),
              ),
              IconButton.filledTonal(
                onPressed: () => ref.invalidate(provider),
                tooltip: t.refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DataView(ref.watch(provider), (rows) {
            if (rows.isEmpty) {
              return Notice(
                timer == null ? t.emptyPlan : t.updating,
                icon: Icons.event_note_outlined,
              );
            }
            final names = {
              for (final topic in widget.topics) topic.topicId: topic.name,
            };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Budget(rows),
                const SizedBox(height: 24),
                Text(t.startHere, style: context.fonts.titleLarge),
                const SizedBox(height: 12),
                for (final (index, row) in rows.indexed)
                  _Task(
                    row,
                    names[row.topicId] ?? t.untagged,
                    first: index == 0,
                  ),
              ],
            );
          }, () => ref.invalidate(provider)),
        ],
      ),
    );
  }
}

Color _actionColor(String action) => switch (action) {
  'review' => Ink.sun,
  'practice' => Ink.mint,
  _ => Ink.purple,
};

class _Budget extends StatelessWidget {
  const new(this.rows);
  final List<Activity> rows;

  @override
  Widget build(BuildContext context) {
    final total = rows.fold(0, (n, row) => n + row.minutes);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 20, 20),
      decoration: BoxDecoration(
        color: Ink.navy,
        borderRadius: BorderRadius.circular(28),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth <
              110 + MediaQuery.textScalerOf(context).scale(138);
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t.planBudget,
                      style: context.fonts.bodyMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          '$total',
                          style: context.fonts.headlineLarge?.copyWith(
                            color: Colors.white,
                            fontSize: 44,
                            height: 1.25,
                          ),
                        ),
                        Text(
                          context.t.minutes,
                          style: context.fonts.titleLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 12),
                ExcludeSemantics(
                  child: CustomPaint(
                    painter: _TimeSplit(rows, total),
                    child: const SizedBox.square(
                      dimension: 98,
                      child: Icon(
                        Icons.timer_outlined,
                        size: 36,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// Each arc corresponds to a task in priority order. Color matches its icon.
class _TimeSplit extends CustomPainter {
  const new(this.rows, this.minutes);
  final List<Activity> rows;
  final int minutes;
  @override
  void paint(Canvas canvas, Size size) {
    if (minutes <= 0) return;
    final ring = (Offset.zero & size).deflate(6);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11;
    var angle = -math.pi / 2;
    for (final row in rows) {
      final sweep = 2 * math.pi * row.minutes / minutes;
      final gap = rows.length == 1 ? 0.0 : math.min(.085, sweep * .18);
      canvas.drawArc(
        ring,
        angle + gap / 2,
        sweep - gap,
        false,
        brush..color = _actionColor(row.action),
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_TimeSplit oldDelegate) => rows != oldDelegate.rows;
}

class _Task extends StatelessWidget {
  const new(this.row, this.topic, {required this.first});
  final Activity row;
  final String topic;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (icon, action) = switch (row.action) {
      'review' => (Icons.auto_stories_outlined, t.review),
      'practice' => (Icons.edit_note_rounded, t.practice),
      _ => (Icons.quiz_outlined, t.assess),
    };
    final colors = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(
        color: first ? colors.primary : colors.outlineVariant,
        width: first ? 1.5 : 1,
      ),
    );
    void start() => unawaited(startFocus(context, row, topic));
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Material(
        shape: shape,
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: start,
            child: Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (MediaQuery.textScalerOf(context).scale(16) < 24) ...[
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _actionColor(row.action),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(icon, size: 25, color: Ink.navy),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(topic, style: context.fonts.titleMedium),
                            const SizedBox(height: 3),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Text(action, style: context.fonts.bodySmall),
                                Text(
                                  '${row.minutes} ${t.minutes}',
                                  style: context.fonts.labelMedium,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!first) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.play_circle_outline_rounded,
                          size: 30,
                          color: colors.primary,
                          semanticLabel: t.focusStart,
                        ),
                      ],
                    ],
                  ),
                  if (first) ...[
                    const SizedBox(height: 16),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              color: colors.onPrimary,
                            ),
                            Text(
                              t.focusStart,
                              style: context.fonts.labelLarge?.copyWith(
                                color: colors.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
