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
          TextButton.icon(
            onPressed: choose,
            label: Text(t.scope),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(height: 16),
          Text(t.mastery, style: context.fonts.titleLarge),
          DataView(
            ref.watch(mastery),
            (rows) => Column(
              children: [
                for (final topic in widget.topics)
                  bar(context, topic.name, rows[topic.topicId]),
              ],
            ),
            () => ref.invalidate(mastery),
          ),
        ],
      ),
    );
  }

  Widget bar(BuildContext context, String name, double? value) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(name, style: context.fonts.titleMedium),
            Text(
              value == null ? context.t.notStarted : _pct(value),
              style: context.fonts.labelLarge,
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
          value: value ?? 0,
          color: context.colors.secondary,
          backgroundColor: context.colors.surfaceContainerHighest,
          semanticsLabel: name,
        ),
      ],
    ),
  );
}

class _Score extends StatelessWidget {
  const new(this.result);
  final Readiness result;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final score = result.score;
    return Container(
      padding: const EdgeInsetsDirectional.all(24),
      decoration: BoxDecoration(
        color: Ink.navy,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          if (score == null)
            Text(
              t.unrated,
              textAlign: TextAlign.center,
              style: context.fonts.titleMedium?.copyWith(color: Colors.white),
            )
          else
            RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                duration: context.motion(520),
                tween: Tween(begin: 0, end: score),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => SizedBox.square(
                  dimension: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: value,
                        strokeCap: StrokeCap.round,
                        strokeWidth: 12,
                        color: Ink.sun,
                        backgroundColor: const Color(0xff40547f),
                        semanticsLabel: t.readiness,
                      ),
                      Center(
                        child: FittedBox(
                          child: Text(
                            _pct(score),
                            style: context.fonts.headlineLarge?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 24),
          Text(
            '${t.coverage}  \u2066${_pct(result.coverage)}\u2069',
            style: context.fonts.titleMedium?.copyWith(color: Ink.mint),
          ),
          Text(
            '${t.assessed}  \u2066${result.assessedTopicCount} / ${result.topicCount}\u2069',
            textAlign: TextAlign.center,
            style: context.fonts.bodyMedium?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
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
    heightFactor: .8,
    child: Column(
      children: [
        Heading(context.t.scope),
        Text(context.t.pickLimit),
        Expanded(
          child: ListView.builder(
            itemCount: widget.topics.length,
            itemBuilder: (context, index) {
              final topic = widget.topics[index];
              final checked = widget.chosen.contains(topic.topicId);
              return CheckboxListTile(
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
