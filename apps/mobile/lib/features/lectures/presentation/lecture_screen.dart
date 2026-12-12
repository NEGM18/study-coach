import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/courses/domain/models.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';
import 'package:study_coach/features/lectures/domain/models.dart';

class LectureScreen extends ConsumerWidget {
  const new(this.course, this.id, this.topics, {super.key});
  final int course;
  final int id;
  final List<Topic> topics;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final provider = lectureProvider(id);
    ref.listen(provider, (_, state) {
      final status = state.value?.status;
      if (status == 'done' || status == 'failed') {
        ref.invalidate(lecturesProvider(course));
      }
    });
    final lecture = ref.watch(provider);
    final ready =
        lecture.value?.status == 'done' && lecture.value?.courseId == course;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.lectures),
        actions: const [LanguageButton()],
      ),
      bottomNavigationBar: ready
          ? ActionArea(
              FilledButton.icon(
                key: const Key('open-quiz'),
                onPressed: () =>
                    context.push('/courses/$course/lectures/$id/quiz'),
                icon: const Icon(Icons.quiz_outlined),
                label: Text(t.start),
              ),
            )
          : null,
      body: PageWidth(
        ListView(
          padding: gutters,
          children: [
            DataView(lecture, (l) {
              if (l.courseId != course) return Notice(t.missing);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Heading(l.title),
                  if (ready)
                    LectureContent(id, topics)
                  else if (l.status == 'failed') ...[
                    Text(t.jobFailed, style: context.fonts.titleMedium),
                    Notice(
                      t.jobHint,
                      icon: Icons.error_outline,
                      child: FilledButton(
                        onPressed: () =>
                            context.replace('/courses/$course/upload'),
                        child: Text(t.upload),
                      ),
                    ),
                  ] else ...[
                    LinearProgressIndicator(semanticsLabel: t.processing),
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l.status == 'pending' ? t.pending : t.processing,
                        style: context.fonts.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(t.jobWait),
                  ],
                ],
              );
            }, () => ref.invalidate(provider)),
          ],
        ),
      ),
    );
  }
}

class LectureContent extends ConsumerStatefulWidget {
  const new(this.id, this.topics, {super.key});
  final int id;
  final List<Topic> topics;
  @override
  ConsumerState<LectureContent> createState() => _LectureContentState();
}

class _LectureContentState extends ConsumerState<LectureContent> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final summary = summaryProvider(widget.id);
    final chunks = excerptsProvider(widget.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudyTabs([t.summary, t.excerpts], tab, (i) => setState(() => tab = i)),
        if (tab == 0)
          DataView(ref.watch(summary), (s) {
            if (s == null || s.points.isEmpty) {
              return Notice(
                t.pendingSummary,
                onRetry: () => ref.invalidate(summary),
              );
            }
            return Column(
              children: [
                for (final point in s.points) ...[
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            top: 9,
                            end: 12,
                          ),
                          child: Icon(
                            Icons.circle,
                            size: 8,
                            color: context.colors.primary,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SelectableText(
                                point.text,
                                style: context.fonts.bodyLarge,
                              ),
                              TextButton.icon(
                                icon: const Icon(
                                  Icons.format_quote_rounded,
                                  size: 18,
                                ),
                                label: Text(t.source),
                                onPressed: () => showModalBottomSheet<void>(
                                  context: context,
                                  showDragHandle: true,
                                  builder: (context) => SourceSheet(
                                    widget.id,
                                    point.chunkId,
                                    widget.topics,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                ],
              ],
            );
          }, () => ref.invalidate(summary))
        else
          DataView(
            ref.watch(chunks),
            (rows) => rows.isEmpty
                ? Notice(t.emptyExcerpts)
                : Column(
                    children: [
                      for (final row in rows) ExcerptTile(row, widget.topics),
                    ],
                  ),
            () => ref.invalidate(chunks),
          ),
      ],
    );
  }
}

class SourceSheet extends ConsumerWidget {
  const new(this.id, this.chunk, this.topics, {super.key});
  final int id;
  final String chunk;
  final List<Topic> topics;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = excerptsProvider(id);
    return SafeArea(
      child: SingleChildScrollView(
        padding: gutters,
        child: DataView(ref.watch(provider), (list) {
          final excerpt = list.where((e) => e.chunkId == chunk).firstOrNull;
          return excerpt == null
              ? Notice(context.t.missing)
              : ExcerptTile(excerpt, topics);
        }, () => ref.invalidate(provider)),
      ),
    );
  }
}

class ExcerptTile extends StatelessWidget {
  const new(this.row, this.topics, {super.key});
  final Excerpt row;
  final List<Topic> topics;
  String time(double s) =>
      '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final name = topics
        .where((t) => t.topicId == row.topicId)
        .firstOrNull
        ?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          name ?? context.t.untagged,
          style: context.fonts.titleMedium?.copyWith(
            color: context.colors.primary,
          ),
        ),
        if (row.slideNo != null)
          Text(
            '${context.t.page} ${row.slideNo}',
            style: context.fonts.bodySmall,
          ),
        if (row.startS != null)
          Text(
            [
              time(row.startS!),
              if (row.endS != null) time(row.endS!),
            ].join(' – '),
            style: context.fonts.bodySmall,
            textDirection: TextDirection.ltr,
          ),
        const SizedBox(height: 8),
        SelectableText(row.text, style: context.fonts.bodyLarge),
        const SizedBox(height: 20),
        const Divider(),
      ],
    );
  }
}
