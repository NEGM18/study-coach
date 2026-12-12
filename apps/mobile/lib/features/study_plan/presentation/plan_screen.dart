import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/study_plan/data/plan.dart';
import 'package:study_coach/features/study_plan/domain/models.dart';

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
              IconButton(
                onPressed: () => ref.invalidate(provider),
                tooltip: t.refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 20),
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
            final total = rows.fold(0, (n, r) => n + r.minutes);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$total ${t.minutes}',
                  style: context.fonts.titleLarge?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final row in rows)
                  activity(context, row, names[row.topicId] ?? t.untagged),
              ],
            );
          }, () => ref.invalidate(provider)),
        ],
      ),
    );
  }

  Widget activity(BuildContext context, Activity row, String title) {
    final t = context.t;
    final (icon, action) = switch (row.action) {
      'review' => (Icons.auto_stories_outlined, t.review),
      'practice' => (Icons.edit_note_rounded, t.practice),
      _ => (Icons.quiz_outlined, t.assess),
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 16),
          child: Row(
            children: [
              BadgeIcon(icon),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.fonts.titleMedium),
                    Text(action, style: context.fonts.bodyMedium),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${row.minutes} ${t.minutes}',
                style: context.fonts.titleSmall,
              ),
            ],
          ),
        ),
        const Divider(),
      ],
    );
  }
}
