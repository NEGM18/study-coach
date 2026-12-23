import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/lecture_topics.dart';
import 'package:study_coach/core/data/study_models.dart';

TranscriptSegment _segment(
  String chunkId, {
  int? topicId,
  double start = 0,
  int? slideNo,
}) => TranscriptSegment(
  start: start,
  end: start + 5,
  text: 'text of $chunkId',
  chunkId: chunkId,
  topicId: topicId,
  slideNo: slideNo,
);

const Map<int, String> _names = <int, String>{
  1: 'Deadlocks',
  2: 'Semaphores',
  3: 'Paging',
};

void main() {
  test('a chunk row keeps its id, Model C topic and slide number', () {
    final segment = TranscriptSegment.fromJson(const <String, Object?>{
      'chunk_id': 'l7_s004',
      'text': 'A deadlock needs four conditions.',
      'topic_id': 24,
      'start_s': null,
      'end_s': null,
      'slide_no': 4,
    });
    expect(segment.chunkId, 'l7_s004');
    expect(segment.topicId, 24);
    expect(segment.slideNo, 4);
    expect(segment.start, 0);

    final untagged = TranscriptSegment.fromJson(const <String, Object?>{
      'text': 'older API',
      'start_s': 12.5,
      'end_s': 20,
    });
    expect(untagged.topicId, isNull);
    expect(untagged.slideNo, isNull);
    expect(untagged.chunkId, isNull);
  });

  test('topic chips count excerpts, most first, ties in lecture order', () {
    final segments = <TranscriptSegment>[
      _segment('a', topicId: 2),
      _segment('b', topicId: 1),
      _segment('c', topicId: 1),
      _segment('d', topicId: 3),
      _segment('e'),
      _segment('f', topicId: 99),
    ];
    final counts = lectureTopicCounts(segments, _names);
    expect(
      <(int, String, int)>[
        for (final count in counts) (count.topicId, count.name, count.count),
      ],
      <(int, String, int)>[
        (1, 'Deadlocks', 2),
        (2, 'Semaphores', 1),
        (3, 'Paging', 1),
      ],
    );
  });

  test('a lecture Model C has not tagged yet has no chips', () {
    expect(
      lectureTopicCounts(<TranscriptSegment>[_segment('a')], _names),
      isEmpty,
    );
  });

  test('a chip shows only its topic; no chip shows all', () {
    final segments = <TranscriptSegment>[
      _segment('a', topicId: 1),
      _segment('b', topicId: 2),
      _segment('c', topicId: 1),
    ];
    expect(segmentsForTopic(segments, null), segments);
    expect(segmentsForTopic(segments, 1).map((s) => s.chunkId), <String>[
      'a',
      'c',
    ]);
  });

  test('recordings are placed by time, slides and PDFs by number', () {
    final segment = _segment('a', start: 760, slideNo: 4);
    final time = excerptPlace(segment, SourceType.audio)!;
    expect(time.kind, ExcerptPlaceKind.time);
    expect(time.seconds, 760);

    final slide = excerptPlace(segment, SourceType.slides)!;
    expect((slide.kind, slide.number), (ExcerptPlaceKind.slide, 4));

    final page = excerptPlace(segment, SourceType.pdf)!;
    expect((page.kind, page.number), (ExcerptPlaceKind.page, 4));

    expect(excerptPlace(_segment('b'), SourceType.slides), isNull);
  });

  test('a summary point finds the place and topic of its excerpt', () {
    final segments = <TranscriptSegment>[
      _segment('a', topicId: 1, start: 10),
      _segment('b', topicId: 2, start: 760),
    ];
    final source = summarySource(
      const SummaryPoint(chunkId: 'b', text: 'Use a semaphore.'),
      segments,
      SourceType.audio,
      _names,
    )!;
    expect(source.place!.seconds, 760);
    expect(source.topicName, 'Semaphores');

    expect(
      summarySource(
        const SummaryPoint(chunkId: 'zz', text: 'unknown'),
        segments,
        SourceType.audio,
        _names,
      ),
      isNull,
    );
  });
}
