import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One finished quiz, kept for the history list and stats.
class QuizRecord {
  const new({
    required this.courseId,
    required this.title,
    required this.correct,
    required this.total,
    required this.finishedAt,
  });

  final int courseId;
  final String title;
  final int correct;
  final int total;
  final DateTime finishedAt;
}

/// Device-side state for the review build: who is signed in, setup answers,
/// checked plan tasks and quiz history. Kept in memory for the app session.
///
/// The API has no endpoints for profile, exam dates or notifications yet, so
/// the seeded values below are SIMULATED sample data (see README, Demo mode).
class SessionState {
  const new({
    required this.isOnboarded,
    required this.isSignedIn,
    required this.userName,
    required this.email,
    required this.selectedCourseIds,
    required this.examDates,
    required this.dailyMinutes,
    required this.streakDays,
    required this.doneTaskKeys,
    required this.quizHistory,
    required this.weeklyMinutes,
    required this.unreadNotifications,
    required this.notificationPrefs,
  });

  factory initial() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return SessionState(
      isOnboarded: false,
      isSignedIn: false,
      userName: 'عمر نجم',
      email: 'omar@student.nmu.edu.eg',
      selectedCourseIds: const <int>{1, 2, 3, 4},
      examDates: <int, DateTime>{
        1: today.add(const Duration(days: 12)),
        2: today.add(const Duration(days: 21)),
      },
      dailyMinutes: 60,
      streakDays: 5,
      doneTaskKeys: const <String>{},
      quizHistory: <QuizRecord>[
        QuizRecord(
          courseId: 2,
          title: 'Lecture 5: CPU Scheduling',
          correct: 4,
          total: 5,
          finishedAt: today.subtract(const Duration(days: 1)),
        ),
        QuizRecord(
          courseId: 2,
          title: 'Memory management',
          correct: 8,
          total: 10,
          finishedAt: today.subtract(const Duration(days: 3)),
        ),
      ],
      weeklyMinutes: const <int>[30, 25, 60, 30, 55, 70, 40],
      unreadNotifications: 2,
      notificationPrefs: const <String, bool>{
        'lectureReady': true,
        'planUpdated': true,
        'examSoon': true,
        'dailyReminder': false,
      },
    );
  }

  final bool isOnboarded;
  final bool isSignedIn;
  final String userName;
  final String email;
  final Set<int> selectedCourseIds;
  final Map<int, DateTime> examDates;
  final int dailyMinutes;
  final int streakDays;
  final Set<String> doneTaskKeys;
  final List<QuizRecord> quizHistory;
  final List<int> weeklyMinutes;
  final int unreadNotifications;
  final Map<String, bool> notificationPrefs;

  String get firstName => userName.split(' ').first;

  String get initial => userName.isEmpty ? '?' : userName.substring(0, 1);

  /// Days until the exam of [courseId], or null when no date is set.
  int? daysUntilExam(int courseId) {
    final date = examDates[courseId];
    if (date == null) {
      return null;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return date.difference(today).inDays;
  }

  /// The selected course with the nearest exam; the coach talks about it.
  int get focusCourseId {
    final dated =
        examDates.entries
            .where((entry) => selectedCourseIds.contains(entry.key))
            .toList()
          ..sort((a, b) => a.value.compareTo(b.value));
    if (dated.isNotEmpty) {
      return dated.first.key;
    }
    return selectedCourseIds.isEmpty ? 1 : selectedCourseIds.first;
  }

  double get quizAccuracy {
    final total = quizHistory.fold<int>(0, (sum, quiz) => sum + quiz.total);
    if (total == 0) {
      return 0;
    }
    final correct = quizHistory.fold<int>(0, (sum, quiz) => sum + quiz.correct);
    return correct / total;
  }

  SessionState copyWith({
    bool? isOnboarded,
    bool? isSignedIn,
    String? userName,
    String? email,
    Set<int>? selectedCourseIds,
    Map<int, DateTime>? examDates,
    int? dailyMinutes,
    Set<String>? doneTaskKeys,
    List<QuizRecord>? quizHistory,
    int? unreadNotifications,
    Map<String, bool>? notificationPrefs,
  }) {
    return SessionState(
      isOnboarded: isOnboarded ?? this.isOnboarded,
      isSignedIn: isSignedIn ?? this.isSignedIn,
      userName: userName ?? this.userName,
      email: email ?? this.email,
      selectedCourseIds: selectedCourseIds ?? this.selectedCourseIds,
      examDates: examDates ?? this.examDates,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
      streakDays: streakDays,
      doneTaskKeys: doneTaskKeys ?? this.doneTaskKeys,
      quizHistory: quizHistory ?? this.quizHistory,
      weeklyMinutes: weeklyMinutes,
      unreadNotifications: unreadNotifications ?? this.unreadNotifications,
      notificationPrefs: notificationPrefs ?? this.notificationPrefs,
    );
  }
}

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => SessionState.initial();

  /// A real account starts empty: no sample courses, quizzes, streak or
  /// exam dates. Login then restores the joined courses from the server.
  void startAccount({required String name, required String email}) {
    state = SessionState(
      isOnboarded: true,
      isSignedIn: true,
      userName: name,
      email: email,
      selectedCourseIds: const <int>{},
      examDates: <int, DateTime>{},
      dailyMinutes: 60,
      streakDays: 1,
      doneTaskKeys: const <String>{},
      quizHistory: const <QuizRecord>[],
      weeklyMinutes: List<int>.filled(7, 0),
      unreadNotifications: 0,
      notificationPrefs: state.notificationPrefs,
    );
  }

  void finishOnboarding() => state = state.copyWith(isOnboarded: true);

  void signIn({String? name, String? email}) => state = state.copyWith(
    isSignedIn: true,
    isOnboarded: true,
    userName: name != null && name.trim().isNotEmpty ? name.trim() : null,
    email: email != null && email.trim().isNotEmpty ? email.trim() : null,
  );

  void signOut() => state = state.copyWith(isSignedIn: false);

  void setSelectedCourses(Set<int> courseIds) =>
      state = state.copyWith(selectedCourseIds: courseIds);

  void toggleCourse(int courseId) {
    final next = <int>{...state.selectedCourseIds};
    if (!next.remove(courseId)) {
      next.add(courseId);
    }
    state = state.copyWith(selectedCourseIds: next);
  }

  void setExamDate(int courseId, DateTime date) => state = state.copyWith(
    examDates: <int, DateTime>{...state.examDates, courseId: date},
  );

  void setDailyMinutes(int minutes) =>
      state = state.copyWith(dailyMinutes: minutes);

  void toggleTask(String key) {
    final next = <String>{...state.doneTaskKeys};
    if (!next.remove(key)) {
      next.add(key);
    }
    state = state.copyWith(doneTaskKeys: next);
  }

  void addQuiz(QuizRecord record) => state = state.copyWith(
    quizHistory: <QuizRecord>[record, ...state.quizHistory],
  );

  void markNotificationsRead() =>
      state = state.copyWith(unreadNotifications: 0);

  void setNotificationPref(String key, {required bool isOn}) =>
      state = state.copyWith(
        notificationPrefs: <String, bool>{
          ...state.notificationPrefs,
          key: isOn,
        },
      );
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);
