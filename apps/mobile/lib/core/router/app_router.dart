import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/auth/presentation/auth_screen.dart';
import 'package:study_coach/features/courses/data/courses.dart';
import 'package:study_coach/features/courses/presentation/course_screen.dart';
import 'package:study_coach/features/courses/presentation/library_screen.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/features/lectures/presentation/upload_screen.dart';
import 'package:study_coach/features/quizzes/presentation/quiz_screen.dart';

int _id(GoRouterState state, [String name = 'course']) =>
    int.tryParse(state.pathParameters[name] ?? '') ?? 0;

final Provider<GoRouter> appRouterProvider = Provider((ref) {
  final auth = ref.watch(sessionProvider);
  final router = GoRouter(
    refreshListenable: auth,
    redirect: (_, state) {
      if (auth.userId == null) {
        return state.matchedLocation == '/sign-in' ? null : '/sign-in';
      }
      if (state.matchedLocation == '/sign-in' ||
          state.pathParameters.values.any((s) => (int.tryParse(s) ?? 0) < 1)) {
        return '/';
      }
      return null;
    },
    errorBuilder: (context, _) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => context.go('/'),
          child: Text(context.t.courses),
        ),
      ),
    ),
    routes: [
      GoRoute(path: '/sign-in', builder: (_, _) => const AuthScreen()),
      GoRoute(
        path: '/',
        builder: (_, _) => const LibraryScreen(),
        routes: [
          GoRoute(
            path: 'courses/:course',
            builder: (_, s) =>
                CourseScreen(_id(s), switch (s.uri.queryParameters['tab']) {
                  '1' => 1,
                  '2' => 2,
                  _ => 0,
                }, afterQuiz: s.uri.queryParameters['refresh'] == 'quiz'),
            routes: [
              GoRoute(path: 'upload', builder: (_, s) => UploadScreen(_id(s))),
              GoRoute(
                path: 'lectures/:id',
                builder: (_, s) => _LectureRoute(_id(s), _id(s, 'id')),
                routes: [
                  GoRoute(
                    path: 'quiz',
                    builder: (_, s) => QuizScreen(_id(s), _id(s, 'id')),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _LectureRoute extends ConsumerWidget {
  const new(this.course, this.id);
  final int course;
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = topicsProvider(course);
    final topics = ref.watch(provider);
    if (topics.hasValue) return LectureScreen(course, id, topics.requireValue);
    return Scaffold(
      appBar: AppBar(),
      body: DataView(
        topics,
        (_) => const SizedBox.shrink(),
        () => ref.invalidate(provider),
      ),
    );
  }
}
