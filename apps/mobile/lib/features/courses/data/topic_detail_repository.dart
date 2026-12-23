import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/courses/domain/topic_detail.dart';

export 'package:study_coach/features/courses/domain/topic_detail.dart';

/// One topic's detail, read again each time its screen opens so a quiz just
/// taken shows in the history.
final FutureProviderFamily<TopicDetail, (int, int)> topicDetailProvider =
    FutureProvider.autoDispose.family<TopicDetail, (int, int)>((
      ref,
      ids,
    ) async {
      final (courseId, topicId) = ids;
      final json = await ref
          .watch(studyCoachApiProvider)
          .getTopicDetail(courseId, topicId);
      return TopicDetail.fromJson(json);
    });
