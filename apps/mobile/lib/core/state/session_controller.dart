import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/student_profile.dart';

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

/// Totals over every finished quiz on the server ("14 quizzes · 71%
/// correct"), which can be more than the newest quizzes in the list.
class QuizTotals {
  const new({
    required this.quizCount,
    required this.questionCount,
    required this.correctCount,
  });

  final int quizCount;
  final int questionCount;
  final int correctCount;
}

/// Device-side state: who is signed in, setup answers, checked plan tasks
/// and quiz history, kept in memory for the app session.
///
/// For a signed-in account the name, daily minutes, exam dates, streak and
/// weekly minutes come from the server (`GET /me`, see ProfileSync) and every
/// change is saved there. The seeded values in [SessionState.initial] are
/// SIMULATED sample data, shown only before sign-in and in demo mode (see
/// README, Demo mode). Notification switches are still device-only.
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
    this.hasStudiedToday = false,
    this.hasServerAccount = false,
    this.quizTotals,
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

  /// Whether today already counts toward [streakDays].
  final bool hasStudiedToday;

  /// Whether a real (Supabase) account is signed in, so the profile, exam
  /// dates and streak are saved on the server. False for local and demo
  /// sign-ins, which keep everything on the phone.
  final bool hasServerAccount;
  final Set<String> doneTaskKeys;
  final List<QuizRecord> quizHistory;

  /// The server's totals for a real account; null means count [quizHistory].
  final QuizTotals? quizTotals;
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

  /// How many quizzes the student finished.
  int get quizCount => quizTotals?.quizCount ?? quizHistory.length;

  /// Share of right answers over every finished quiz.
  double get quizAccuracy {
    final totals = quizTotals;
    if (totals != null) {
      return totals.questionCount == 0
          ? 0
          : totals.correctCount / totals.questionCount;
    }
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
    int? streakDays,
    bool? hasStudiedToday,
    Set<String>? doneTaskKeys,
    List<QuizRecord>? quizHistory,
    QuizTotals? quizTotals,
    List<int>? weeklyMinutes,
    bool? hasServerAccount,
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
      streakDays: streakDays ?? this.streakDays,
      hasStudiedToday: hasStudiedToday ?? this.hasStudiedToday,
      hasServerAccount: hasServerAccount ?? this.hasServerAccount,
      doneTaskKeys: doneTaskKeys ?? this.doneTaskKeys,
      quizHistory: quizHistory ?? this.quizHistory,
      quizTotals: quizTotals ?? this.quizTotals,
      weeklyMinutes: weeklyMinutes ?? this.weeklyMinutes,
      unreadNotifications: unreadNotifications ?? this.unreadNotifications,
      notificationPrefs: notificationPrefs ?? this.notificationPrefs,
    );
  }
}

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => SessionState.initial();

  /// A real account starts empty: no sample courses, quizzes, streak or
  /// exam dates. Login then restores the joined courses and the profile
  /// (name, exam dates, streak) from the server.
  void startAccount({required String name, required String email}) {
    state = SessionState(
      isOnboarded: true,
      isSignedIn: true,
      userName: name,
      email: email,
      selectedCourseIds: const <int>{},
      examDates: <int, DateTime>{},
      dailyMinutes: 60,
      streakDays: 0,
      doneTaskKeys: const <String>{},
      quizHistory: const <QuizRecord>[],
      weeklyMinutes: List<int>.filled(7, 0),
      unreadNotifications: 0,
      notificationPrefs: state.notificationPrefs,
      hasServerAccount: true,
    );
  }

  void finishOnboarding() => state = state.copyWith(isOnboarded: true);

  void signIn({String? name, String? email}) => state = state.copyWith(
    isSignedIn: true,
    isOnboarded: true,
    hasServerAccount: false,
    userName: name != null && name.trim().isNotEmpty ? name.trim() : null,
    email: email != null && email.trim().isNotEmpty ? email.trim() : null,
  );

  void signOut() =>
      state = state.copyWith(isSignedIn: false, hasServerAccount: false);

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

  void clearExamDate(int courseId) => state = state.copyWith(
    examDates: <int, DateTime>{...state.examDates}..remove(courseId),
  );

  void setDailyMinutes(int minutes) =>
      state = state.copyWith(dailyMinutes: minutes);

  void setUserName(String name) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) {
      state = state.copyWith(userName: trimmed);
    }
  }

  /// Uses the server's profile. An empty server name keeps the local one
  /// (the name given at sign-up), which ProfileSync then saves.
  void applyProfile(StudentProfile profile) => state = state.copyWith(
    userName: profile.displayName.isEmpty ? null : profile.displayName,
    dailyMinutes: profile.dailyMinutes,
    examDates: profile.examDates,
    streakDays: profile.streakDays,
    hasStudiedToday: profile.hasStudiedToday,
    weeklyMinutes: profile.weeklyMinutes,
  );

  void applyStudyStats(StudyStats stats) => state = state.copyWith(
    streakDays: stats.streakDays,
    hasStudiedToday: stats.hasStudiedToday,
    weeklyMinutes: stats.weeklyMinutes,
  );

  void toggleTask(String key) {
    final next = <String>{...state.doneTaskKeys};
    if (!next.remove(key)) {
      next.add(key);
    }
    state = state.copyWith(doneTaskKeys: next);
  }

  void addQuiz(QuizRecord record) {
    final totals = state.quizTotals;
    state = state.copyWith(
      quizHistory: <QuizRecord>[record, ...state.quizHistory],
      quizTotals: totals == null
          ? null
          : QuizTotals(
              quizCount: totals.quizCount + 1,
              questionCount: totals.questionCount + record.total,
              correctCount: totals.correctCount + record.correct,
            ),
    );
  }

  /// Uses the server's quiz history (`GET /quiz-results`).
  void applyQuizHistory(List<QuizRecord> records, QuizTotals totals) =>
      state = state.copyWith(quizHistory: records, quizTotals: totals);

  /// Uses the server's totals after a quiz was saved there.
  void applyQuizTotals(QuizTotals totals) =>
      state = state.copyWith(quizTotals: totals);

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
