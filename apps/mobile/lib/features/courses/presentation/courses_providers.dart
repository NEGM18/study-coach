import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/courses/data/api_courses_repository.dart';
import 'package:study_coach/features/courses/domain/course_entities.dart';
import 'package:study_coach/features/courses/domain/courses_repository.dart';

final Provider<CoursesRepository> coursesRepositoryProvider =
    Provider<CoursesRepository>((ref) {
      final apiClient = ref.watch(apiClientProvider);
      return ApiCoursesRepository(apiClient: apiClient);
    });

final FutureProvider<List<CourseEntity>> coursesListProvider =
    FutureProvider<List<CourseEntity>>(
      (ref) async => await ref.watch(coursesRepositoryProvider).fetchCourses(),
      retry: (_, _) => null,
    );

final FutureProviderFamily<List<CourseTopicEntity>, int> courseTopicsProvider =
    FutureProvider.family<List<CourseTopicEntity>, int>(
      (ref, courseId) async =>
          await ref.watch(coursesRepositoryProvider).fetchTopics(courseId),
      retry: (_, _) => null,
    );

class JoinCourseController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> join(int courseId) async {
    state = const AsyncLoading<void>();
    final repository = ref.read(coursesRepositoryProvider);
    final result = await AsyncValue.guard<void>(
      () => repository.joinCourse(courseId),
    );
    if (result.hasError) {
      state = AsyncError<void>(result.error!, result.stackTrace!);
      return false;
    }
    ref.invalidate(courseTopicsProvider(courseId));
    state = const AsyncData<void>(null);
    return true;
  }
}

final AsyncNotifierProvider<JoinCourseController, void>
joinCourseControllerProvider =
    AsyncNotifierProvider<JoinCourseController, void>(
      JoinCourseController.new,
      retry: (_, _) => null,
    );
