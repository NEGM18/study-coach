import 'package:study_coach/core/data/study_models.dart';

/// A topic chip in a lecture's Content tab: one syllabus topic that Model C
/// tagged in the lecture, with how many excerpts carry it.
class LectureTopicCount {
  const new({required this.topicId, required this.name, required this.count});

  final int topicId;
  final String name;
  final int count;
}

/// Topic id to display name for a course's syllabus topics.
Map<int, String> topicNames(
  List<Topic> topics, {
  required bool isArabic,
}) => <int, String>{
  for (final topic in topics) topic.id: topic.displayName(isArabic: isArabic),
};

/// The topics Model C found in [segments], most excerpts first; topics with
/// the same count keep the order they first come up in the lecture. Excerpts
/// not tagged yet, or tagged with a topic the course no longer has, get no
/// chip (they still count under "All").
List<LectureTopicCount> lectureTopicCounts(
  List<TranscriptSegment> segments,
  Map<int, String> names,
) {
  final counts = <int, int>{};
  for (final segment in segments) {
    final topicId = segment.topicId;
    if (topicId == null || !names.containsKey(topicId)) continue;
    counts[topicId] = (counts[topicId] ?? 0) + 1;
  }
  final order = counts.keys.toList();
  final firstSeen = <int, int>{
    for (final (index, topicId) in order.indexed) topicId: index,
  };
  order.sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : firstSeen[a]!.compareTo(firstSeen[b]!);
  });
  return <LectureTopicCount>[
    for (final topicId in order)
      LectureTopicCount(
        topicId: topicId,
        name: names[topicId]!,
        count: counts[topicId]!,
      ),
  ];
}

/// The excerpts shown for the chosen chip; a null [topicId] is "All".
List<TranscriptSegment> segmentsForTopic(
  List<TranscriptSegment> segments,
  int? topicId,
) => topicId == null
    ? segments
    : segments.where((segment) => segment.topicId == topicId).toList();

enum ExcerptPlaceKind { time, slide, page }

/// Where an excerpt sits in its lecture: a time in the recording, or the
/// slide or page it was read from.
class ExcerptPlace {
  const new({required this.kind, this.seconds = 0, this.number = 0});

  final ExcerptPlaceKind kind;

  /// Start time, for [ExcerptPlaceKind.time].
  final double seconds;

  /// Slide or page number, for the other kinds.
  final int number;
}

/// Recordings place an excerpt by time; slides and PDFs by slide or page
/// number. Null when the lecture's data has neither.
ExcerptPlace? excerptPlace(TranscriptSegment segment, SourceType sourceType) {
  if (sourceType == SourceType.audio) {
    return ExcerptPlace(kind: ExcerptPlaceKind.time, seconds: segment.start);
  }
  final slideNo = segment.slideNo;
  if (slideNo == null) return null;
  return ExcerptPlace(
    kind: sourceType == SourceType.pdf
        ? ExcerptPlaceKind.page
        : ExcerptPlaceKind.slide,
    number: slideNo,
  );
}

/// Where a summary point comes from: the place of its excerpt and the topic
/// Model C gave that excerpt.
class SummarySource {
  const new({this.place, this.topicName});

  final ExcerptPlace? place;
  final String? topicName;

  bool get isEmpty => place == null && topicName == null;
}

/// The source of [point] in this lecture, or null when its excerpt isn't
/// among [segments] (for example while they are still loading).
SummarySource? summarySource(
  SummaryPoint point,
  List<TranscriptSegment> segments,
  SourceType sourceType,
  Map<int, String> names,
) {
  for (final segment in segments) {
    if (segment.chunkId == null || segment.chunkId != point.chunkId) continue;
    final source = SummarySource(
      place: excerptPlace(segment, sourceType),
      topicName: names[segment.topicId],
    );
    return source.isEmpty ? null : source;
  }
  return null;
}
