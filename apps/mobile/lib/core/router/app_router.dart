import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/router/home_shell_screen.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/features/auth/presentation/auth_screen.dart';
import 'package:study_coach/features/courses/presentation/course_detail_screen.dart';
import 'package:study_coach/features/courses/presentation/courses_screen.dart';
import 'package:study_coach/features/lectures/presentation/lecture_detail_screen.dart';
import 'package:study_coach/features/lectures/presentation/lecture_upload_screen.dart';
import 'package:study_coach/features/mastery/presentation/mastery_screen.dart';
import 'package:study_coach/features/readiness/presentation/readiness_screen.dart';
import 'package:study_coach/features/study_plan/presentation/study_plan_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

abstract final class AppRoutes {
  static const String home = '/';
  static const String health = '/health';
  static const String login = '/login';
  static const String courses = '/courses';
}

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<int>(0);
  ref
    ..listen(authSessionProvider, (_, _) {
      refreshNotifier.value += 1;
    })
    ..onDispose(refreshNotifier.dispose);

  final initialUser = ref.read(authSessionProvider);
  final router = GoRouter(
    initialLocation: initialUser == null ? AppRoutes.login : AppRoutes.courses,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == AppRoutes.health) {
        return null;
      }
      final isLoggedIn = ref.read(authSessionProvider) != null;
      final isAtLogin = path == AppRoutes.login;
      if (!isLoggedIn && !isAtLogin) {
        return AppRoutes.login;
      }
      if (isLoggedIn && (isAtLogin || path == AppRoutes.home)) {
        return AppRoutes.courses;
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.home,
        redirect: (context, state) => ref.read(authSessionProvider) == null
            ? AppRoutes.login
            : AppRoutes.courses,
      ),
      GoRoute(
        path: AppRoutes.health,
        builder: (context, state) => const HomeShellScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.courses,
        builder: (context, state) => const CoursesScreen(),
        routes: <RouteBase>[
          GoRoute(
            path: ':courseId',
            builder: (context, state) {
              final courseId = int.tryParse(
                state.pathParameters['courseId'] ?? '',
              );
              if (courseId == null || courseId <= 0) {
                return const _NotFoundScreen();
              }
              return CourseDetailScreen(courseId: courseId);
            },
            routes: <RouteBase>[
              GoRoute(
                path: 'upload',
                builder: (context, state) {
                  final courseId = int.tryParse(
                    state.pathParameters['courseId'] ?? '',
                  );
                  if (courseId == null || courseId <= 0) {
                    return const _NotFoundScreen();
                  }
                  return LectureUploadScreen(courseId: courseId);
                },
              ),
              GoRoute(
                path: 'mastery',
                builder: (context, state) {
                  final courseId = int.tryParse(
                    state.pathParameters['courseId'] ?? '',
                  );
                  if (courseId == null || courseId <= 0) {
                    return const _NotFoundScreen();
                  }
                  return MasteryScreen(courseId: courseId);
                },
              ),
              GoRoute(
                path: 'readiness',
                builder: (context, state) {
                  final courseId = int.tryParse(
                    state.pathParameters['courseId'] ?? '',
                  );
                  if (courseId == null || courseId <= 0) {
                    return const _NotFoundScreen();
                  }
                  return ReadinessScreen(courseId: courseId);
                },
              ),
              GoRoute(
                path: 'study-plan',
                builder: (context, state) {
                  final courseId = int.tryParse(
                    state.pathParameters['courseId'] ?? '',
                  );
                  if (courseId == null || courseId <= 0) {
                    return const _NotFoundScreen();
                  }
                  return StudyPlanScreen(courseId: courseId);
                },
              ),
              GoRoute(
                path: 'lectures/:lectureId',
                builder: (context, state) {
                  final courseId = int.tryParse(
                    state.pathParameters['courseId'] ?? '',
                  );
                  final lectureId = int.tryParse(
                    state.pathParameters['lectureId'] ?? '',
                  );
                  if (courseId == null ||
                      courseId <= 0 ||
                      lectureId == null ||
                      lectureId <= 0) {
                    return const _NotFoundScreen();
                  }
                  return LectureDetailScreen(
                    courseId: courseId,
                    lectureId: lectureId,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => const _NotFoundScreen(),
  );
  ref.onDispose(router.dispose);
  return router;
});

class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                l10n.routerNotFoundTitle,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go(AppRoutes.courses),
                child: Text(l10n.routerBackHomeButton),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
