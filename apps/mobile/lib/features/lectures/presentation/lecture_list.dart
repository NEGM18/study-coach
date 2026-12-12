import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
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
    final state = ref.watch(provider);
    final historyUnavailable =
        state.error is ApiException &&
        (state.error! as ApiException).statusCode == 405;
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
        if (historyUnavailable)
          Notice(t.availableLater, icon: Icons.history_rounded)
        else
          DataView(
            state,
            (items) => items.isEmpty
                ? Notice(t.noLectures)
                : Column(
                    children: [
                      for (final l in items) ...[
                        Material(
                          color: context.colors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(
                              color: context.colors.outlineVariant,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            minVerticalPadding: 12,
                            contentPadding:
                                const EdgeInsetsDirectional.symmetric(
                                  horizontal: 14,
                                ),
                            leading: BadgeIcon(
                              l.sourceType == 'audio'
                                  ? Icons.graphic_eq_rounded
                                  : Icons.description_outlined,
                            ),
                            title: Text(
                              l.title,
                              style: context.fonts.titleMedium,
                            ),
                            subtitle: Text(
                              [
                                switch (l.status) {
                                  'done' => t.ready,
                                  'failed' => t.jobFailed,
                                  'processing' => t.processing,
                                  _ => t.pending,
                                },
                                DateFormat.MMMd(
                                  Localizations.localeOf(context).languageCode,
                                ).format(l.createdAt.toLocal()),
                              ].join('  ·  '),
                              style: context.fonts.bodySmall,
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => context.push(
                              '/courses/$course/lectures/${l.lectureId}',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
            () => ref.invalidate(provider),
          ),
      ],
    );
  }
}
