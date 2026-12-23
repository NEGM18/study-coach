import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:study_coach/core/data/quiz_request.dart';
import 'package:study_coach/features/auth/presentation/auth_screens.dart';
import 'package:study_coach/features/auth/presentation/session_expired_screen.dart';
import 'package:study_coach/features/chat/presentation/chat_screen.dart';
import 'package:study_coach/features/courses/presentation/courses_screens.dart';
import 'package:study_coach/features/courses/presentation/topic_detail_screen.dart';
import 'package:study_coach/features/flashcards/presentation/flashcards_screen.dart';
import 'package:study_coach/features/invites/presentation/join_screens.dart';
import 'package:study_coach/features/lectures/presentation/lecture_screen.dart';
import 'package:study_coach/features/lectures/presentation/record_screen.dart';
import 'package:study_coach/features/lectures/presentation/saved_lectures_screen.dart';
import 'package:study_coach/features/lectures/presentation/upload_screen.dart';
import 'package:study_coach/features/notifications/presentation/notifications_screen.dart';
import 'package:study_coach/features/onboarding/presentation/onboarding_screens.dart';
import 'package:study_coach/features/profile/presentation/info_screens.dart';
import 'package:study_coach/features/profile/presentation/profile_screens.dart';
import 'package:study_coach/features/progress/presentation/progress_screen.dart';
import 'package:study_coach/features/quick_session/domain/quick_session_plan.dart';
import 'package:study_coach/features/quick_session/presentation/quick_session_screen.dart';
import 'package:study_coach/features/quiz/presentation/quiz_screens.dart';
import 'package:study_coach/features/setup/presentation/setup_screens.dart';
import 'package:study_coach/features/study_plan/presentation/study_plan_screen.dart';

const String homeRoutePath = '/';
const String splashRoutePath = '/splash';

int _id(GoRouterState state, String name) =>
    int.tryParse(state.pathParameters[name] ?? '') ?? 0;

int? _query(GoRouterState state, String name) =>
    int.tryParse(state.uri.queryParameters[name] ?? '');

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: splashRoutePath,
    routes: <RouteBase>[
      GoRoute(
        path: splashRoutePath,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const AuthFormScreen(isSignUp: false),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const AuthFormScreen(isSignUp: true),
      ),
      GoRoute(
        path: '/check-email',
        builder: (context, state) =>
            ConfirmEmailScreen(email: state.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(
        path: '/session-expired',
        builder: (context, state) => const SessionExpiredScreen(),
      ),
      GoRoute(
        path: '/forgot',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/setup/courses',
        builder: (context, state) => const PickCoursesScreen(),
      ),
      GoRoute(
        path: '/setup/exams',
        builder: (context, state) => const ExamDatesScreen(),
      ),
      GoRoute(
        path: '/setup/time',
        builder: (context, state) => const DailyTimeScreen(),
      ),
      GoRoute(
        path: homeRoutePath,
        builder: (context, state) => const ChatScreen(),
      ),
      GoRoute(
        path: '/plan',
        builder: (context, state) => const StudyPlanScreen(),
      ),
      GoRoute(
        path: '/progress',
        builder: (context, state) =>
            ProgressScreen(initialCourseId: _query(state, 'course')),
      ),
      GoRoute(
        path: '/courses',
        builder: (context, state) => const CoursesScreen(),
      ),
      GoRoute(
        path: '/courses/:id',
        builder: (context, state) =>
            CourseDetailScreen(courseId: _id(state, 'id')),
      ),
      GoRoute(
        path: '/courses/:id/topics/:topicId',
        builder: (context, state) => TopicDetailScreen(
          courseId: _id(state, 'id'),
          topicId: _id(state, 'topicId'),
        ),
      ),
      // Class invites: studycoach://app/join/<code> and the https link from
      // INVITE_LINK_BASE both open /join/<code>; /join is manual entry.
      GoRoute(
        path: '/join',
        builder: (context, state) => const JoinCodeScreen(),
      ),
      GoRoute(
        path: '/join/:code',
        builder: (context, state) =>
            JoinInviteScreen(code: state.pathParameters['code'] ?? ''),
      ),
      GoRoute(
        path: '/lectures/:id',
        builder: (context, state) => LectureScreen(
          lectureId: _id(state, 'id'),
          // Opened from a quiz source: play the recording from this second.
          startAt: double.tryParse(state.uri.queryParameters['t'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/saved',
        builder: (context, state) => const SavedLecturesScreen(),
      ),
      GoRoute(
        path: '/upload',
        builder: (context, state) => UploadScreen(
          initialCourseId: _query(state, 'course'),
          recordingPath: state.uri.queryParameters['recording'],
        ),
      ),
      GoRoute(
        path: '/record',
        builder: (context, state) =>
            RecordScreen(initialCourseId: _query(state, 'course')),
      ),
      GoRoute(
        path: '/flashcards/due',
        builder: (context, state) => const FlashcardsScreen(),
      ),
      GoRoute(
        path: '/flashcards/:lectureId',
        builder: (context, state) =>
            FlashcardsScreen(lectureId: _id(state, 'lectureId')),
      ),
      GoRoute(
        path: '/quiz/start',
        builder: (context, state) => QuizStartScreen(
          courseId: _query(state, 'course') ?? 1,
          initialTopicId: _query(state, 'topic'),
        ),
      ),
      // A sampled quiz: /quiz/session?scope=topic|lecture|course|placement
      // &course=..&topic=1,2&lecture=..&count=10 (see QuizRequest.location).
      GoRoute(
        path: '/quiz/session',
        builder: (context, state) => QuizScreen(
          request: QuizRequest.fromQuery(state.uri.queryParameters),
        ),
      ),
      GoRoute(
        path: '/quiz/:lectureId',
        builder: (context, state) => QuizScreen(
          request: QuizRequest(
            scope: QuizScope.lecture,
            lectureId: _id(state, 'lectureId'),
            courseId: _query(state, 'course'),
          ),
          maxQuestions: _query(state, 'max'),
        ),
      ),
      // Opened by the watch: studycoach://app/session/quick?minutes=2&source=watch
      GoRoute(
        path: quickSessionRoutePath,
        builder: (context, state) => QuickSessionScreen(
          minutes: _query(state, 'minutes') ?? defaultQuickSessionMinutes,
        ),
      ),
      GoRoute(
        path: '/quizzes',
        builder: (context, state) => const QuizzesScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(path: '/help', builder: (context, state) => const HelpScreen()),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: '/settings/time',
        builder: (context, state) => const DailyTimeScreen(isSetup: false),
      ),
      GoRoute(
        path: '/settings/exams',
        builder: (context, state) => const ExamDatesScreen(isSetup: false),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
