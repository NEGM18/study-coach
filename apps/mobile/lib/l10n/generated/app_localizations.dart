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

  /// No description provided for @authWelcomeHeading.
  ///
  /// In ar, this message translates to:
  /// **'ابدأ رحلة مذاكرتك الذكية'**
  String get authWelcomeHeading;

  /// No description provided for @authWelcomeSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'سجّل الدخول أو أنشئ حسابًا جديدًا للوصول إلى مقرراتك ومحاضراتك.'**
  String get authWelcomeSubtitle;

  /// No description provided for @authLoginTab.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get authLoginTab;

  /// No description provided for @authSignUpTab.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب'**
  String get authSignUpTab;

  /// No description provided for @authEmailLabel.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get authEmailLabel;

  /// No description provided for @authPasswordLabel.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور'**
  String get authPasswordLabel;

  /// No description provided for @authEmailRequiredError.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني مطلوب.'**
  String get authEmailRequiredError;

  /// No description provided for @authEmailInvalidError.
  ///
  /// In ar, this message translates to:
  /// **'يرجى إدخال بريد إلكتروني صحيح.'**
  String get authEmailInvalidError;

  /// No description provided for @authPasswordTooShortError.
  ///
  /// In ar, this message translates to:
  /// **'يجب ألا تقل كلمة المرور عن 8 أحرف.'**
  String get authPasswordTooShortError;

  /// No description provided for @authLoginButton.
  ///
  /// In ar, this message translates to:
  /// **'دخول'**
  String get authLoginButton;

  /// No description provided for @authSignUpButton.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء الحساب'**
  String get authSignUpButton;

  /// No description provided for @authInvalidCredentialsError.
  ///
  /// In ar, this message translates to:
  /// **'بيانات الدخول غير صحيحة. تحقق من البريد وكلمة المرور.'**
  String get authInvalidCredentialsError;

  /// No description provided for @authEmailInUseError.
  ///
  /// In ar, this message translates to:
  /// **'هذا البريد الإلكتروني مستخدم بالفعل.'**
  String get authEmailInUseError;

  /// No description provided for @authSignOutTooltip.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get authSignOutTooltip;

  /// No description provided for @coursesTitle.
  ///
  /// In ar, this message translates to:
  /// **'المقررات الدراسية'**
  String get coursesTitle;

  /// No description provided for @coursesEmptyTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مقررات متاحة حاليًا'**
  String get coursesEmptyTitle;

  /// No description provided for @coursesEmptySubtitle.
  ///
  /// In ar, this message translates to:
  /// **'ستظهر المقررات الدراسية هنا فور إضافتها.'**
  String get coursesEmptySubtitle;

  /// No description provided for @coursesJoinTitle.
  ///
  /// In ar, this message translates to:
  /// **'انضم إلى هذا المقرر'**
  String get coursesJoinTitle;

  /// No description provided for @coursesJoinSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'انضم إلى المقرر لعرض موضوعات المنهج ورفع المحاضرات ومتابعة تقدمك.'**
  String get coursesJoinSubtitle;

  /// No description provided for @coursesJoinButton.
  ///
  /// In ar, this message translates to:
  /// **'الانضمام إلى المقرر'**
  String get coursesJoinButton;

  /// No description provided for @coursesProgressSectionTitle.
  ///
  /// In ar, this message translates to:
  /// **'التقدم وخطة المذاكرة'**
  String get coursesProgressSectionTitle;

  /// No description provided for @coursesNavMastery.
  ///
  /// In ar, this message translates to:
  /// **'إتقان الموضوعات'**
  String get coursesNavMastery;

  /// No description provided for @coursesNavReadiness.
  ///
  /// In ar, this message translates to:
  /// **'الاستعداد للامتحان'**
  String get coursesNavReadiness;

  /// No description provided for @coursesNavStudyPlan.
  ///
  /// In ar, this message translates to:
  /// **'خطة المذاكرة'**
  String get coursesNavStudyPlan;

  /// No description provided for @coursesTopicsSectionTitle.
  ///
  /// In ar, this message translates to:
  /// **'موضوعات المقرر'**
  String get coursesTopicsSectionTitle;

  /// No description provided for @coursesTopicsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد موضوعات مسجلة لهذا المقرر بعد.'**
  String get coursesTopicsEmpty;

  /// No description provided for @coursesLecturesSectionTitle.
  ///
  /// In ar, this message translates to:
  /// **'المحاضرات'**
  String get coursesLecturesSectionTitle;

  /// No description provided for @coursesLecturesEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لم يتم رفع أي محاضرات في هذا المقرر بعد.'**
  String get coursesLecturesEmpty;

  /// No description provided for @coursesUploadLectureButton.
  ///
  /// In ar, this message translates to:
  /// **'رفع محاضرة'**
  String get coursesUploadLectureButton;

  /// No description provided for @lecturesUploadTitle.
  ///
  /// In ar, this message translates to:
  /// **'رفع محاضرة جديدة'**
  String get lecturesUploadTitle;

  /// No description provided for @lecturesTitleLabel.
  ///
  /// In ar, this message translates to:
  /// **'عنوان المحاضرة'**
  String get lecturesTitleLabel;

  /// No description provided for @lecturesTitleRequiredError.
  ///
  /// In ar, this message translates to:
  /// **'يرجى إدخال عنوان المحاضرة.'**
  String get lecturesTitleRequiredError;

  /// No description provided for @lecturesPickFileButton.
  ///
  /// In ar, this message translates to:
  /// **'اختيار ملف (PDF أو شرائح أو صوت)'**
  String get lecturesPickFileButton;

  /// No description provided for @lecturesNoFileSelectedError.
  ///
  /// In ar, this message translates to:
  /// **'يرجى اختيار ملف المحاضرة أولًا.'**
  String get lecturesNoFileSelectedError;

  /// No description provided for @lecturesSelectedFileLabel.
  ///
  /// In ar, this message translates to:
  /// **'الملف المختار: {fileName}'**
  String lecturesSelectedFileLabel(String fileName);

  /// No description provided for @lecturesSupportedFormatsHint.
  ///
  /// In ar, this message translates to:
  /// **'الصيغ المدعومة: PDF, PPT, PPTX, M4A, MP3, FLAC, WAV, AAC (بحد أقصى 50 ميجابايت).'**
  String get lecturesSupportedFormatsHint;

  /// No description provided for @lecturesSubmitUploadButton.
  ///
  /// In ar, this message translates to:
  /// **'بدء الرفع والمعالجة'**
  String get lecturesSubmitUploadButton;

  /// No description provided for @lecturesUploadingProgress.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ رفع الملف... {percent}%'**
  String lecturesUploadingProgress(int percent);

  /// No description provided for @lecturesStatusPending.
  ///
  /// In ar, this message translates to:
  /// **'في قائمة الانتظار'**
  String get lecturesStatusPending;

  /// No description provided for @lecturesStatusProcessing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ المعالجة'**
  String get lecturesStatusProcessing;

  /// No description provided for @lecturesStatusDone.
  ///
  /// In ar, this message translates to:
  /// **'جاهزة'**
  String get lecturesStatusDone;

  /// No description provided for @lecturesStatusFailed.
  ///
  /// In ar, this message translates to:
  /// **'فشلت المعالجة'**
  String get lecturesStatusFailed;

  /// No description provided for @lecturesSourcePdf.
  ///
  /// In ar, this message translates to:
  /// **'ملف PDF'**
  String get lecturesSourcePdf;

  /// No description provided for @lecturesSourceSlides.
  ///
  /// In ar, this message translates to:
  /// **'شرائح عرض'**
  String get lecturesSourceSlides;

  /// No description provided for @lecturesSourceAudio.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل صوتي'**
  String get lecturesSourceAudio;

  /// No description provided for @lecturesProcessingCardTitle.
  ///
  /// In ar, this message translates to:
  /// **'حالة معالجة المحاضرة'**
  String get lecturesProcessingCardTitle;

  /// No description provided for @lecturesProcessingPendingBody.
  ///
  /// In ar, this message translates to:
  /// **'تم استلام المحاضرة وفي انتظار بدء المعالجة في الخادم...'**
  String get lecturesProcessingPendingBody;

  /// No description provided for @lecturesProcessingRunningBody.
  ///
  /// In ar, this message translates to:
  /// **'يقوم الخادم الآن باستخراج النص وتصنيف المقاطع حسب موضوعات المقرر...'**
  String get lecturesProcessingRunningBody;

  /// No description provided for @lecturesProcessingFailedBody.
  ///
  /// In ar, this message translates to:
  /// **'تعذرت معالجة هذه المحاضرة. يرجى التحقق من الملف والمحاولة مجددًا.'**
  String get lecturesProcessingFailedBody;

  /// No description provided for @lecturesRefreshStatusButton.
  ///
  /// In ar, this message translates to:
  /// **'تحديث الحالة'**
  String get lecturesRefreshStatusButton;

  /// No description provided for @lecturesChunksSectionTitle.
  ///
  /// In ar, this message translates to:
  /// **'مقاطع المحاضرة المصنفة بالموضوعات'**
  String get lecturesChunksSectionTitle;

  /// No description provided for @lecturesChunksEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مقاطع نصية مستخرجة لهذه المحاضرة.'**
  String get lecturesChunksEmpty;

  /// No description provided for @lecturesChunkUntagged.
  ///
  /// In ar, this message translates to:
  /// **'غير مصنف'**
  String get lecturesChunkUntagged;

  /// No description provided for @lecturesChunkSlideLabel.
  ///
  /// In ar, this message translates to:
  /// **'شريحة {slideNo}'**
  String lecturesChunkSlideLabel(int slideNo);

  /// No description provided for @lecturesChunkConfidenceLabel.
  ///
  /// In ar, this message translates to:
  /// **'ثقة التصنيف {percent}%'**
  String lecturesChunkConfidenceLabel(int percent);

  /// No description provided for @lecturesChunkReadMore.
  ///
  /// In ar, this message translates to:
  /// **'قراءة المزيد'**
  String get lecturesChunkReadMore;

  /// No description provided for @lecturesChunkReadLess.
  ///
  /// In ar, this message translates to:
  /// **'عرض أقل'**
  String get lecturesChunkReadLess;

  /// No description provided for @lecturesTopicSheetClose.
  ///
  /// In ar, this message translates to:
  /// **'إغلاق'**
  String get lecturesTopicSheetClose;

  /// No description provided for @masteryTitle.
  ///
  /// In ar, this message translates to:
  /// **'مستوى إتقان الموضوعات'**
  String get masteryTitle;

  /// No description provided for @masteryEmptyTitle.
  ///
  /// In ar, this message translates to:
  /// **'لم تبدأ أي اختبارات بعد'**
  String get masteryEmptyTitle;

  /// No description provided for @masteryEmptySubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أكمل اختبارًا قصيرًا في أحد موضوعات المقرر ليظهر تقدير إتقانك هنا.'**
  String get masteryEmptySubtitle;

  /// No description provided for @masterySummaryCard.
  ///
  /// In ar, this message translates to:
  /// **'تم تقييم {assessed} من أصل {total} موضوعات'**
  String masterySummaryCard(int assessed, int total);

  /// No description provided for @masteryNotStartedLabel.
  ///
  /// In ar, this message translates to:
  /// **'لم يبدأ بعد'**
  String get masteryNotStartedLabel;

  /// No description provided for @masteryPercentLabel.
  ///
  /// In ar, this message translates to:
  /// **'{percent}%'**
  String masteryPercentLabel(int percent);

  /// No description provided for @masteryTopicFallback.
  ///
  /// In ar, this message translates to:
  /// **'موضوع #{topicId}'**
  String masteryTopicFallback(int topicId);

  /// No description provided for @readinessTitle.
  ///
  /// In ar, this message translates to:
  /// **'الاستعداد للامتحان'**
  String get readinessTitle;

  /// No description provided for @readinessSelectTopicsHeading.
  ///
  /// In ar, this message translates to:
  /// **'نطاق موضوعات الامتحان'**
  String get readinessSelectTopicsHeading;

  /// No description provided for @readinessSelectTopicsHint.
  ///
  /// In ar, this message translates to:
  /// **'اختر موضوعًا واحدًا على الأقل لحساب درجة استعدادك للامتحان.'**
  String get readinessSelectTopicsHint;

  /// No description provided for @readinessNoTopicsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد موضوعات متاحة لحساب الاستعداد في هذا المقرر.'**
  String get readinessNoTopicsEmpty;

  /// No description provided for @readinessScoreLabel.
  ///
  /// In ar, this message translates to:
  /// **'تقدير الاستعداد'**
  String get readinessScoreLabel;

  /// No description provided for @readinessUnassessedLabel.
  ///
  /// In ar, this message translates to:
  /// **'لم يتم تقييم الموضوعات المختارة بعد'**
  String get readinessUnassessedLabel;

  /// No description provided for @readinessCoverageLabel.
  ///
  /// In ar, this message translates to:
  /// **'تغطية التقييم: {assessed} من {total} ({percent}%)'**
  String readinessCoverageLabel(int assessed, int total, int percent);

  /// No description provided for @studyPlanTitle.
  ///
  /// In ar, this message translates to:
  /// **'خطة المذاكرة الذكية'**
  String get studyPlanTitle;

  /// No description provided for @studyPlanEmptyTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد خطة مذاكرة بعد'**
  String get studyPlanEmptyTitle;

  /// No description provided for @studyPlanEmptySubtitle.
  ///
  /// In ar, this message translates to:
  /// **'تُبنى خطة المذاكرة وتُحدَّث تلقائيًا بعد كل محاولة اختبار لتحديد أولوياتك.'**
  String get studyPlanEmptySubtitle;

  /// No description provided for @studyPlanTotalMinutesCard.
  ///
  /// In ar, this message translates to:
  /// **'إجمالي وقت المذاكرة المقترح: {minutes} دقيقة'**
  String studyPlanTotalMinutesCard(int minutes);

  /// No description provided for @studyPlanActionAssess.
  ///
  /// In ar, this message translates to:
  /// **'تقييم مبدئي'**
  String get studyPlanActionAssess;

  /// No description provided for @studyPlanActionPractice.
  ///
  /// In ar, this message translates to:
  /// **'تدريب مكثف'**
  String get studyPlanActionPractice;

  /// No description provided for @studyPlanActionReview.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة سريعة'**
  String get studyPlanActionReview;

  /// No description provided for @studyPlanMinutesBadge.
  ///
  /// In ar, this message translates to:
  /// **'{minutes} دقيقة'**
  String studyPlanMinutesBadge(int minutes);

  /// No description provided for @studyPlanPriorityBadge.
  ///
  /// In ar, this message translates to:
  /// **'أولوية #{position}'**
  String studyPlanPriorityBadge(int position);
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
