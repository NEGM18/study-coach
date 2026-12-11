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
}
