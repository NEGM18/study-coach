// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AI Study Coach';

  @override
  String get coreSwitchLanguageTooltip => 'Switch language';

  @override
  String get coreLanguageArabic => 'العربية';

  @override
  String get coreLanguageEnglish => 'English';

  @override
  String get coreRetryButton => 'Retry';

  @override
  String get coreLoadingLabel => 'Loading...';

  @override
  String get coreEmptyStateTitle => 'No data available yet';

  @override
  String coreFlavorLabel(String flavor) {
    return 'Environment: $flavor';
  }

  @override
  String get coreErrorNetwork =>
      'Could not reach the server. Check your internet connection and try again.';

  @override
  String get coreErrorUnauthorized =>
      'Your session expired or sign-in is required to continue.';

  @override
  String get coreErrorForbidden =>
      'Course membership is required to access this content.';

  @override
  String get coreErrorNotFound => 'The requested item was not found.';

  @override
  String get coreErrorConflict =>
      'The submitted data conflicts with an existing record.';

  @override
  String get coreErrorPayloadTooLarge =>
      'File size exceeds the 50 MB upload limit.';

  @override
  String get coreErrorUnsupportedMedia =>
      'Unsupported file type for this lecture source.';

  @override
  String get coreErrorValidation => 'Please check your input and try again.';

  @override
  String get coreErrorServer =>
      'The service is temporarily unavailable. Please try again shortly.';

  @override
  String get coreErrorUnknown => 'An unexpected error occurred.';

  @override
  String get homeWelcomeTitle => 'Welcome to AI Study Coach';

  @override
  String get homeWelcomeSubtitle =>
      'Upload your lectures, read grounded summaries, and track topic mastery in Arabic and English.';

  @override
  String get homeApiStatusTitle => 'Server Connection Status';

  @override
  String get homeApiHealthy => 'Connected to server and healthy';

  @override
  String get homeApiEmptyConfig => 'Server base URL is not configured yet.';

  @override
  String get homeCheckConnectionButton => 'Check connection';

  @override
  String get routerNotFoundTitle => 'Page not found';

  @override
  String get routerBackHomeButton => 'Back to home';

  @override
  String get authWelcomeHeading => 'Start Your Smart Study Journey';

  @override
  String get authWelcomeSubtitle =>
      'Log in or create an account to access your courses and lectures.';

  @override
  String get authLoginTab => 'Log in';

  @override
  String get authSignUpTab => 'Sign up';

  @override
  String get authEmailLabel => 'Email address';

  @override
  String get authPasswordLabel => 'Password';

  @override
  String get authEmailRequiredError => 'Email address is required.';

  @override
  String get authEmailInvalidError => 'Please enter a valid email address.';

  @override
  String get authPasswordTooShortError =>
      'Password must be at least 8 characters.';

  @override
  String get authLoginButton => 'Log in';

  @override
  String get authSignUpButton => 'Create account';

  @override
  String get authInvalidCredentialsError =>
      'Invalid credentials. Check your email and password.';

  @override
  String get authEmailInUseError => 'This email address is already in use.';

  @override
  String get authSignOutTooltip => 'Log out';

  @override
  String get coursesTitle => 'Courses';

  @override
  String get coursesEmptyTitle => 'No courses available yet';

  @override
  String get coursesEmptySubtitle =>
      'Seeded courses will appear here once configured.';

  @override
  String get coursesJoinTitle => 'Join this course';

  @override
  String get coursesJoinSubtitle =>
      'Enroll in this course to view syllabus topics, upload lectures, and track progress.';

  @override
  String get coursesJoinButton => 'Join course';

  @override
  String get coursesProgressSectionTitle => 'Progress & Study Plan';

  @override
  String get coursesNavMastery => 'Topic Mastery';

  @override
  String get coursesNavReadiness => 'Exam Readiness';

  @override
  String get coursesNavStudyPlan => 'Study Plan';

  @override
  String get coursesTopicsSectionTitle => 'Course Topics';

  @override
  String get coursesTopicsEmpty =>
      'No syllabus topics registered for this course yet.';

  @override
  String get coursesLecturesSectionTitle => 'Lectures';

  @override
  String get coursesLecturesEmpty =>
      'No lectures uploaded for this course yet.';

  @override
  String get coursesUploadLectureButton => 'Upload lecture';

  @override
  String get lecturesUploadTitle => 'Upload New Lecture';

  @override
  String get lecturesTitleLabel => 'Lecture title';

  @override
  String get lecturesTitleRequiredError => 'Please enter a lecture title.';

  @override
  String get lecturesPickFileButton => 'Choose file (PDF, slides, or audio)';

  @override
  String get lecturesNoFileSelectedError =>
      'Please select a lecture file first.';

  @override
  String lecturesSelectedFileLabel(String fileName) {
    return 'Selected file: $fileName';
  }

  @override
  String get lecturesSupportedFormatsHint =>
      'Supported formats: PDF, PPT, PPTX, M4A, MP3, FLAC, WAV, AAC (up to 50 MB).';

  @override
  String get lecturesSubmitUploadButton => 'Upload and process';

  @override
  String lecturesUploadingProgress(int percent) {
    return 'Uploading file... $percent%';
  }

  @override
  String get lecturesStatusPending => 'Queued';

  @override
  String get lecturesStatusProcessing => 'Processing';

  @override
  String get lecturesStatusDone => 'Ready';

  @override
  String get lecturesStatusFailed => 'Failed';

  @override
  String get lecturesSourcePdf => 'PDF document';

  @override
  String get lecturesSourceSlides => 'Presentation slides';

  @override
  String get lecturesSourceAudio => 'Audio recording';

  @override
  String get lecturesProcessingCardTitle => 'Lecture Processing Status';

  @override
  String get lecturesProcessingPendingBody =>
      'Your lecture is queued and waiting for the worker to start...';

  @override
  String get lecturesProcessingRunningBody =>
      'The worker is extracting text and tagging chunks with syllabus topics...';

  @override
  String get lecturesProcessingFailedBody =>
      'Processing failed for this lecture. Check the file and try uploading again.';

  @override
  String get lecturesRefreshStatusButton => 'Refresh status';

  @override
  String get lecturesChunksSectionTitle => 'Topic-Tagged Chunks';

  @override
  String get lecturesChunksEmpty =>
      'No extracted chunks found for this lecture.';

  @override
  String get lecturesChunkUntagged => 'Untagged';

  @override
  String lecturesChunkSlideLabel(int slideNo) {
    return 'Slide $slideNo';
  }

  @override
  String lecturesChunkConfidenceLabel(int percent) {
    return 'Confidence $percent%';
  }

  @override
  String get lecturesChunkReadMore => 'Read more';

  @override
  String get lecturesChunkReadLess => 'Show less';

  @override
  String get lecturesTopicSheetClose => 'Close';

  @override
  String get masteryTitle => 'Topic Mastery';

  @override
  String get masteryEmptyTitle => 'No quiz attempts recorded yet';

  @override
  String get masteryEmptySubtitle =>
      'Complete a short quiz on any syllabus topic to see your mastery estimate here.';

  @override
  String masterySummaryCard(int assessed, int total) {
    return '$assessed of $total topics assessed';
  }

  @override
  String get masteryNotStartedLabel => 'Not started';

  @override
  String masteryPercentLabel(int percent) {
    return '$percent%';
  }

  @override
  String masteryTopicFallback(int topicId) {
    return 'Topic #$topicId';
  }

  @override
  String get readinessTitle => 'Exam Readiness';

  @override
  String get readinessSelectTopicsHeading => 'Exam Topic Scope';

  @override
  String get readinessSelectTopicsHint =>
      'Select at least one topic to compute your exam readiness score.';

  @override
  String get readinessNoTopicsEmpty =>
      'No syllabus topics available to calculate readiness for this course.';

  @override
  String get readinessScoreLabel => 'Estimated Readiness';

  @override
  String get readinessUnassessedLabel =>
      'Selected topics have not been assessed yet';

  @override
  String readinessCoverageLabel(int assessed, int total, int percent) {
    return 'Assessment coverage: $assessed of $total ($percent%)';
  }

  @override
  String get studyPlanTitle => 'Dynamic Study Plan';

  @override
  String get studyPlanEmptyTitle => 'No study plan generated yet';

  @override
  String get studyPlanEmptySubtitle =>
      'Your study plan builds and re-plans automatically after every quiz attempt.';

  @override
  String studyPlanTotalMinutesCard(int minutes) {
    return 'Suggested study time: $minutes min';
  }

  @override
  String get studyPlanActionAssess => 'Initial assessment';

  @override
  String get studyPlanActionPractice => 'Focused practice';

  @override
  String get studyPlanActionReview => 'Quick review';

  @override
  String studyPlanMinutesBadge(int minutes) {
    return '$minutes min';
  }

  @override
  String studyPlanPriorityBadge(int position) {
    return 'Priority #$position';
  }
}
