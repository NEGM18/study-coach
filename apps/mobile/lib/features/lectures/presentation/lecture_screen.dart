import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/theme/coach_art.dart';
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
                icon: const Icon(Icons.bolt_rounded),
                label: Text(t.start, textAlign: TextAlign.center),
              ),
            )
          : null,
      body: PageWidth(
        ready
            ? LectureContent(lecture.requireValue, topics)
            : SingleChildScrollView(
                padding: gutters,
                child: DataView(lecture, (l) {
                  if (l.courseId != course) return Notice(t.missing);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _LectureCover(l),
                      const SizedBox(height: 24),
                      if (l.status == 'failed') ...[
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
                        LinearProgressIndicator(
                          semanticsLabel: t.processing,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                        ),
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
              ),
      ),
    );
  }
}

class _LectureCover extends StatelessWidget {
  const new(this.lecture, {this.enlarge, this.large = false});
  final Lecture lecture;
  final VoidCallback? enlarge;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final audio = lecture.sourceType == 'audio';
    final t = context.t;
    final compact =
        MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 355 ||
        lecture.title.length > 28;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: audio ? const Color(0xffcef1e8) : const Color(0xffe3e2ff),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 12, 20),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  audio ? Icons.graphic_eq_rounded : Icons.description_outlined,
                  size: 18,
                  color: Ink.navy,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    audio ? t.showAudio : t.pdfFile,
                    style: context.fonts.labelMedium?.copyWith(color: Ink.navy),
                  ),
                ),
                if (enlarge != null)
                  IconButton(
                    tooltip: large ? t.normalType : t.biggerType,
                    onPressed: enlarge,
                    color: Ink.navy,
                    icon: Icon(
                      large
                          ? Icons.text_decrease_rounded
                          : Icons.text_increase_rounded,
                    ),
                  )
                else
                  const SizedBox(height: 38),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          lecture.title,
                          textDirection: _direction(lecture.title),
                          style: context.fonts.headlineMedium?.copyWith(
                            color: Ink.navy,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(lecture.createdAt.toLocal()),
                        style: context.fonts.bodySmall?.copyWith(
                          color: Ink.navy,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!compact) const SubjectArt(1, size: 95),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LectureContent extends ConsumerStatefulWidget {
  const new(this.lecture, this.topics, {super.key});
  final Lecture lecture;
  final List<Topic> topics;
  @override
  ConsumerState<LectureContent> createState() => _LectureContentState();
}

class _LectureContentState extends ConsumerState<LectureContent> {
  int tab = 0;
  bool large = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final id = widget.lecture.lectureId;
    final summary = summaryProvider(id);
    final excerpts = excerptsProvider(id);
    if (tab == 0) {
      return _reader(
        ref.watch(summary),
        count: (s) => s?.points.length ?? 0,
        empty: t.pendingSummary,
        retry: () => ref.invalidate(summary),
        item: (s, i) {
          final point = s!.points[i];
          return _Note(
            text: point.text,
            large: large,
            footer: TextButton.icon(
              icon: const Icon(Icons.format_quote_rounded, size: 20),
              label: Text(t.source),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                useSafeArea: true,
                builder: (_) =>
                    SourceSheet(id, point.chunkId, widget.topics, large: large),
              ),
            ),
          );
        },
      );
    }
    return _reader(
      ref.watch(excerpts),
      count: (rows) => rows.length,
      empty: t.emptyExcerpts,
      retry: () => ref.invalidate(excerpts),
      item: (rows, i) => ExcerptTile(rows[i], widget.topics, large: large),
    );
  }

  // Keep long lectures lazy, especially transcripts with hundreds of excerpts.
  Widget _reader<T>(
    AsyncValue<T> data, {
    required int Function(T) count,
    required String empty,
    required VoidCallback retry,
    required Widget Function(T, int) item,
  }) {
    final t = context.t;
    final length = data.hasValue && !data.hasError
        ? count(data.requireValue)
        : 0;
    return ListView.builder(
      padding: gutters,
      itemCount: length == 0 ? 2 : length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LectureCover(
                widget.lecture,
                large: large,
                enlarge: () => setState(() => large = !large),
              ),
              const SizedBox(height: 18),
              StudyTabs(
                [t.summary, t.excerpts],
                tab,
                (i) => setState(() => tab = i),
              ),
            ],
          );
        }
        if (length == 0) {
          return DataView(data, (_) => Notice(empty, onRetry: retry), retry);
        }
        return item(data.requireValue, i - 1);
      },
    );
  }
}

class SourceSheet extends ConsumerWidget {
  const new(this.id, this.chunk, this.topics, {this.large = false, super.key});
  final int id;
  final String chunk;
  final List<Topic> topics;
  final bool large;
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
              : ExcerptTile(excerpt, topics, large: large);
        }, () => ref.invalidate(provider)),
      ),
    );
  }
}

class ExcerptTile extends StatelessWidget {
  const new(this.row, this.topics, {this.large = false, super.key});
  final Excerpt row;
  final List<Topic> topics;
  final bool large;
  String time(double s) =>
      '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final name =
        topics.where((t) => t.topicId == row.topicId).firstOrNull?.name ??
        context.t.untagged;
    return _Note(
      text: row.text,
      large: large,
      heading: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            name,
            textDirection: _direction(name),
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
        ],
      ),
    );
  }
}

// A lecture can be written in a different language from the interface.
TextDirection _direction(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr;

class _Note extends StatelessWidget {
  const new({
    required this.text,
    required this.large,
    this.heading,
    this.footer,
  });
  final String text;
  final bool large;
  final Widget? heading;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsetsDirectional.only(bottom: 14),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.colors.outlineVariant),
    ),
    child: Stack(
      children: [
        PositionedDirectional(
          end: 17,
          top: -7,
          child: Icon(
            Icons.bookmark_rounded,
            color: heading == null ? Ink.sun : Ink.mint,
            size: 35,
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            20,
            19,
            20,
            footer == null ? 22 : 8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (heading != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: 40,
                    bottom: 12,
                  ),
                  child: heading,
                )
              else
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Icon(
                      Icons.format_quote_rounded,
                      color: context.colors.primary,
                      size: 32,
                    ),
                  ),
                ),
              SelectableText(
                text,
                textDirection: _direction(text),
                style: context.fonts.bodyLarge?.copyWith(
                  fontSize: large ? 22 : 17,
                  height: 1.75,
                ),
              ),
              if (footer != null) ...[
                const SizedBox(height: 15),
                const Divider(),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: footer,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
