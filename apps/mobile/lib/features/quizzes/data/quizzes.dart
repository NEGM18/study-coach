import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/quizzes/domain/models.dart';

final FutureProviderFamily<List<Question>, int> questionsProvider =
    FutureProvider.autoDispose.family<List<Question>, int>(
      (ref, id) => ref
          .watch(apiClientProvider)
          .list('/lectures/$id/questions', Question.fromJson),
    );
