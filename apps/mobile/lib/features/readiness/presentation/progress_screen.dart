import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/readiness/data/progress.dart';
import 'package:study_coach/features/readiness/domain/models.dart';

String _pct(double value) => '${(value * 100).round()}%';

class ProgressScreen extends ConsumerStatefulWidget {
  const new(this.id, this.topics, {super.key});
  final int id;
  final List<Topic> topics;
  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  late Set<int> selected = widget.topics
      .take(100)
      .map((t) => t.topicId)
      .toSet();

  Future<void> choose() async {
    final selection = await showModalBottomSheet<Set<int>>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _Topics(widget.topics, {...selected}),
    );
    if (mounted && selection != null) setState(() => selected = selection);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (widget.topics.isEmpty) return Notice(t.noTopics);
    final score = readinessProvider((
      course: widget.id,
      ids: (selected.toList()..sort()).join(','),
    ));
    final mastery = masteryProvider(widget.id);
    return RefreshIndicator(
      onRefresh: () async {
        ref
          ..invalidate(score)
          ..invalidate(mastery);
        await Future.wait<Object>([
          ref.read(score.future),
          ref.read(mastery.future),
        ]).then<void>((_) {}, onError: (Object _) {});
      },
      child: ListView(
        padding: gutters,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Heading(t.readiness),
          DataView(ref.watch(score), _Score.new, () => ref.invalidate(score)),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                t.mastery,
                style: context.fonts.titleLarge?.copyWith(fontSize: 19),
              ),
              TextButton.icon(
                onPressed: choose,
                style: TextButton.styleFrom(
                  textStyle: context.fonts.titleSmall,
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
                ),
                label: Text(t.scope),
                icon: const Icon(Icons.tune_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DataView(
            ref.watch(mastery),
            (rows) => DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.surface,
                border: Border.all(color: context.colors.outlineVariant),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 18,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (final topic in widget.topics)
                      if (selected.contains(topic.topicId))
                        _TopicMeter(topic.name, rows[topic.topicId]),
                  ],
                ),
              ),
            ),
            () => ref.invalidate(mastery),
          ),
        ],
      ),
    );
  }
}

class _TopicMeter extends StatelessWidget {
  const new(this.name, this.value);
  final String name;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final amount = value;
    final color = context.colors;
    final label = amount == null ? context.t.notStarted : _pct(amount);
    return Semantics(
      label: name,
      value: label,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(name, style: context.fonts.titleMedium),
                Text(
                  label,
                  style: amount == null
                      ? context.fonts.bodySmall?.copyWith(
                          color: color.onSurfaceVariant,
                        )
                      : context.fonts.titleMedium?.copyWith(
                          color: color.primary,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            LinearProgressIndicator(
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
              value: amount ?? 0,
              color: color.primary,
              backgroundColor: color.surfaceContainerHighest,
            ),
          ],
        ),
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const new(this.result);
  final Readiness result;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final score = result.score;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 20, 18),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: AlignmentDirectional.topEnd,
          radius: 1.25,
          colors: [Color.lerp(Ink.navy, Ink.blue, .46)!, Ink.navy],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          if (score == null) ...[
            const Icon(Icons.speed_rounded, color: Ink.sun, size: 40),
            const SizedBox(height: 12),
            Text(
              t.unrated,
              textAlign: TextAlign.center,
              style: context.fonts.titleMedium?.copyWith(color: Colors.white),
            ),
          ] else ...[
            _Dial(score),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: Text(
                t.meanMastery,
                textAlign: TextAlign.center,
                style: context.fonts.labelLarge?.copyWith(color: Colors.white),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Divider(color: Colors.white24),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 20,
              runSpacing: 12,
              alignment: WrapAlignment.spaceAround,
              children: [
                _Metric(t.coverage, _pct(result.coverage), Ink.mint),
                _Metric(
                  t.assessed,
                  '${result.assessedTopicCount} / ${result.topicCount}',
                  Colors.white,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const new(this.name, this.value, this.color);
  final String name;
  final String value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        name,
        textAlign: TextAlign.center,
        style: context.fonts.bodySmall?.copyWith(color: Colors.white),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        textDirection: TextDirection.ltr,
        style: context.fonts.titleLarge?.copyWith(color: color),
      ),
    ],
  );
}

class _Dial extends StatelessWidget {
  const new(this.score);
  final double score;
  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t.meanMastery,
    value: _pct(score),
    excludeSemantics: true,
    child: RepaintBoundary(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 254),
        child: AspectRatio(
          aspectRatio: 1.82,
          child: TweenAnimationBuilder<double>(
            duration: context.motion(650),
            curve: Curves.easeOutCubic,
            tween: Tween(begin: 0, end: score),
            builder: (context, value, child) => CustomPaint(
              painter: _DialPainter(value, Directionality.of(context)),
              child: child,
            ),
            child: FractionallySizedBox(
              alignment: Alignment.bottomCenter,
              widthFactor: .62,
              heightFactor: .53,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _pct(score),
                  textDirection: TextDirection.ltr,
                  style: context.fonts.headlineLarge?.copyWith(
                    color: Colors.white,
                    fontSize: 50,
                    letterSpacing: -1.6,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// The arc sweeps from the reading edge, just like the topic bars below it.
class _DialPainter extends CustomPainter {
  const new(this.value, this.direction);
  final double value;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    final start = direction == TextDirection.ltr ? math.pi : 0.0;
    final sweep = direction == TextDirection.ltr ? math.pi : -math.pi;
    final ring = Rect.fromCircle(center: center, radius: r * .885);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * .135
      ..color = Colors.white.withValues(alpha: .16);
    canvas.drawArc(ring, start, sweep, false, paint);
    if (value > 0) {
      canvas.drawArc(ring, start, sweep * value, false, paint..color = Ink.sun);
    }
    for (var i = 0; i <= 40; i++) {
      final angle = start + sweep * i / 40;
      final tick = i % 4 == 0;
      paint
        ..strokeWidth = tick ? 2 : 1
        ..color = i / 40 <= value ? Ink.sun : Colors.white38;
      canvas.drawLine(
        center + Offset.fromDirection(angle, r * (tick ? .69 : .73)),
        center + Offset.fromDirection(angle, r * .76),
        paint,
      );
    }
    final point =
        center + Offset.fromDirection(start + sweep * value, ring.width / 2);
    paint.style = PaintingStyle.fill;
    canvas
      ..drawCircle(point, r * .106, paint..color = Ink.sun)
      ..drawCircle(point, r * .066, paint..color = Ink.navy)
      ..drawCircle(point, r * .034, paint..color = Colors.white);
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      value != oldDelegate.value || direction != oldDelegate.direction;
}

class _Topics extends StatefulWidget {
  const new(this.topics, this.chosen);
  final List<Topic> topics;
  final Set<int> chosen;
  @override
  State<_Topics> createState() => _TopicsState();
}

class _TopicsState extends State<_Topics> {
  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .88,
    child: Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: gutters,
            itemCount: widget.topics.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t.scope, style: context.fonts.headlineMedium),
                    const SizedBox(height: 8),
                    Text(context.t.pickLimit, style: context.fonts.bodyMedium),
                    const SizedBox(height: 16),
                  ],
                );
              }
              final topic = widget.topics[index - 1];
              final checked = widget.chosen.contains(topic.topicId);
              return CheckboxListTile(
                contentPadding: EdgeInsetsDirectional.zero,
                title: Text(topic.name),
                value: checked,
                onChanged: !checked && widget.chosen.length >= 100
                    ? null
                    : (v) => setState(() {
                        if (v ?? false) {
                          widget.chosen.add(topic.topicId);
                        } else {
                          widget.chosen.remove(topic.topicId);
                        }
                      }),
              );
            },
          ),
        ),
        ActionArea(
          FilledButton(
            onPressed: widget.chosen.isEmpty
                ? null
                : () => Navigator.pop(context, widget.chosen),
            child: Text(context.t.apply),
          ),
        ),
      ],
    ),
  );
}
