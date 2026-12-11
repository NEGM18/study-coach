import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In ar, this message translates to:
  /// **'مدرب المذاكرة الذكي'**
  String get appTitle;

  /// No description provided for @coreSwitchLanguageTooltip.
  ///
  /// In ar, this message translates to:
  /// **'تغيير اللغة'**
  String get coreSwitchLanguageTooltip;

  /// No description provided for @coreLanguageArabic.
  ///
  /// In ar, this message translates to:
  /// **'العربية'**
  String get coreLanguageArabic;

  /// No description provided for @coreLanguageEnglish.
  ///
  /// In ar, this message translates to:
  /// **'English'**
  String get coreLanguageEnglish;

  /// No description provided for @coreRetryButton.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get coreRetryButton;

  /// No description provided for @coreLoadingLabel.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحميل...'**
  String get coreLoadingLabel;

  /// No description provided for @coreEmptyStateTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد بيانات حاليًا'**
  String get coreEmptyStateTitle;

  /// No description provided for @coreFlavorLabel.
  ///
  /// In ar, this message translates to:
  /// **'بيئة التشغيل: {flavor}'**
  String coreFlavorLabel(String flavor);

  /// No description provided for @coreErrorNetwork.
  ///
  /// In ar, this message translates to:
  /// **'تعذر الاتصال بالخادم. تحقق من اتصال الإنترنت وحاول مرة أخرى.'**
  String get coreErrorNetwork;

  /// No description provided for @coreErrorUnauthorized.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الجلسة أو يلزم تسجيل الدخول للمتابعة.'**
  String get coreErrorUnauthorized;

  /// No description provided for @coreErrorForbidden.
  ///
  /// In ar, this message translates to:
  /// **'يلزم الانضمام إلى هذا المقرر أولًا للوصول إلى محتواه.'**
  String get coreErrorForbidden;

  /// No description provided for @coreErrorNotFound.
  ///
  /// In ar, this message translates to:
  /// **'العنصر المطلوب غير موجود.'**
  String get coreErrorNotFound;

  /// No description provided for @coreErrorConflict.
  ///
  /// In ar, this message translates to:
  /// **'يوجد تعارض في البيانات المرسلة.'**
  String get coreErrorConflict;

  /// No description provided for @coreErrorPayloadTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'حجم الملف يتجاوز الحد المسموح (50 ميجابايت).'**
  String get coreErrorPayloadTooLarge;

  /// No description provided for @coreErrorUnsupportedMedia.
  ///
  /// In ar, this message translates to:
  /// **'نوع الملف غير مدعوم لهذا المصدر.'**
  String get coreErrorUnsupportedMedia;

  /// No description provided for @coreErrorValidation.
  ///
  /// In ar, this message translates to:
  /// **'يرجى مراجعة البيانات المدخلة والمحاولة مرة أخرى.'**
  String get coreErrorValidation;

  /// No description provided for @coreErrorServer.
  ///
  /// In ar, this message translates to:
  /// **'الخدمة غير متاحة مؤقتًا. يرجى المحاولة بعد قليل.'**
  String get coreErrorServer;

  /// No description provided for @coreErrorUnknown.
  ///
  /// In ar, this message translates to:
  /// **'حدث خطأ غير متوقع.'**
  String get coreErrorUnknown;

  /// No description provided for @homeWelcomeTitle.
  ///
  /// In ar, this message translates to:
  /// **'مرحبًا بك في مدرب المذاكرة الذكي'**
  String get homeWelcomeTitle;

  /// No description provided for @homeWelcomeSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'ارفع محاضراتك، راجع الملخصات، واختبر إتقانك للموضوعات باللغتين العربية والإنجليزية.'**
  String get homeWelcomeSubtitle;

  /// No description provided for @homeApiStatusTitle.
  ///
  /// In ar, this message translates to:
  /// **'حالة الاتصال بالخادم'**
  String get homeApiStatusTitle;

  /// No description provided for @homeApiHealthy.
  ///
  /// In ar, this message translates to:
  /// **'الخادم متصل ويعمل بنجاح'**
  String get homeApiHealthy;

  /// No description provided for @homeApiEmptyConfig.
  ///
  /// In ar, this message translates to:
  /// **'لم يتم ضبط عنوان الخادم بعد.'**
  String get homeApiEmptyConfig;

  /// No description provided for @homeCheckConnectionButton.
  ///
  /// In ar, this message translates to:
  /// **'فحص الاتصال'**
  String get homeCheckConnectionButton;

  /// No description provided for @routerNotFoundTitle.
  ///
  /// In ar, this message translates to:
  /// **'الصفحة غير موجودة'**
  String get routerNotFoundTitle;

  /// No description provided for @routerBackHomeButton.
  ///
  /// In ar, this message translates to:
  /// **'العودة إلى الرئيسية'**
  String get routerBackHomeButton;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
