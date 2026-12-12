import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';

class LectureList extends ConsumerWidget {
  const new(this.course, {super.key});
  final int course;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final provider = lecturesProvider(course);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const Key('open-upload'),
          onPressed: () => context.push('/courses/$course/upload'),
          icon: const Icon(Icons.add_rounded),
          label: Text(t.upload),
        ),
        const SizedBox(height: 16),
        DataView(
          ref.watch(provider),
          (items) => items.isEmpty
              ? Notice(t.noLectures)
              : Column(
                  children: [
                    for (final l in items) ...[
                      ListTile(
                        contentPadding: EdgeInsetsDirectional.zero,
                        leading: BadgeIcon(
                          l.sourceType == 'audio'
                              ? Icons.graphic_eq_rounded
                              : Icons.description_outlined,
                        ),
                        title: Text(l.title, style: context.fonts.titleMedium),
                        subtitle: Text(switch (l.status) {
                          'done' => t.ready,
                          'failed' => t.jobFailed,
                          'processing' => t.processing,
                          _ => t.pending,
                        }),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(
                          '/courses/$course/lectures/${l.lectureId}',
                        ),
                      ),
                      const Divider(),
                    ],
                  ],
                ),
          () => ref.invalidate(provider),
        ),
      ],
    );
  }
}
