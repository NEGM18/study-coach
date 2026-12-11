// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'مدرب المذاكرة الذكي';

  @override
  String get coreSwitchLanguageTooltip => 'تغيير اللغة';

  @override
  String get coreLanguageArabic => 'العربية';

  @override
  String get coreLanguageEnglish => 'English';

  @override
  String get coreRetryButton => 'إعادة المحاولة';

  @override
  String get coreLoadingLabel => 'جارٍ التحميل...';

  @override
  String get coreEmptyStateTitle => 'لا توجد بيانات حاليًا';

  @override
  String coreFlavorLabel(String flavor) {
    return 'بيئة التشغيل: $flavor';
  }

  @override
  String get coreErrorNetwork =>
      'تعذر الاتصال بالخادم. تحقق من اتصال الإنترنت وحاول مرة أخرى.';

  @override
  String get coreErrorUnauthorized =>
      'انتهت الجلسة أو يلزم تسجيل الدخول للمتابعة.';

  @override
  String get coreErrorForbidden =>
      'يلزم الانضمام إلى هذا المقرر أولًا للوصول إلى محتواه.';

  @override
  String get coreErrorNotFound => 'العنصر المطلوب غير موجود.';

  @override
  String get coreErrorConflict => 'يوجد تعارض في البيانات المرسلة.';

  @override
  String get coreErrorPayloadTooLarge =>
      'حجم الملف يتجاوز الحد المسموح (50 ميجابايت).';

  @override
  String get coreErrorUnsupportedMedia => 'نوع الملف غير مدعوم لهذا المصدر.';

  @override
  String get coreErrorValidation =>
      'يرجى مراجعة البيانات المدخلة والمحاولة مرة أخرى.';

  @override
  String get coreErrorServer =>
      'الخدمة غير متاحة مؤقتًا. يرجى المحاولة بعد قليل.';

  @override
  String get coreErrorUnknown => 'حدث خطأ غير متوقع.';

  @override
  String get homeWelcomeTitle => 'مرحبًا بك في مدرب المذاكرة الذكي';

  @override
  String get homeWelcomeSubtitle =>
      'ارفع محاضراتك، راجع الملخصات، واختبر إتقانك للموضوعات باللغتين العربية والإنجليزية.';

  @override
  String get homeApiStatusTitle => 'حالة الاتصال بالخادم';

  @override
  String get homeApiHealthy => 'الخادم متصل ويعمل بنجاح';

  @override
  String get homeApiEmptyConfig => 'لم يتم ضبط عنوان الخادم بعد.';

  @override
  String get homeCheckConnectionButton => 'فحص الاتصال';

  @override
  String get routerNotFoundTitle => 'الصفحة غير موجودة';

  @override
  String get routerBackHomeButton => 'العودة إلى الرئيسية';

  @override
  String get authWelcomeHeading => 'ابدأ رحلة مذاكرتك الذكية';

  @override
  String get authWelcomeSubtitle =>
      'سجّل الدخول أو أنشئ حسابًا جديدًا للوصول إلى مقرراتك ومحاضراتك.';

  @override
  String get authLoginTab => 'تسجيل الدخول';

  @override
  String get authSignUpTab => 'إنشاء حساب';

  @override
  String get authEmailLabel => 'البريد الإلكتروني';

  @override
  String get authPasswordLabel => 'كلمة المرور';

  @override
  String get authEmailRequiredError => 'البريد الإلكتروني مطلوب.';

  @override
  String get authEmailInvalidError => 'يرجى إدخال بريد إلكتروني صحيح.';

  @override
  String get authPasswordTooShortError => 'يجب ألا تقل كلمة المرور عن 8 أحرف.';

  @override
  String get authLoginButton => 'دخول';

  @override
  String get authSignUpButton => 'إنشاء الحساب';

  @override
  String get authInvalidCredentialsError =>
      'بيانات الدخول غير صحيحة. تحقق من البريد وكلمة المرور.';

  @override
  String get authEmailInUseError => 'هذا البريد الإلكتروني مستخدم بالفعل.';

  @override
  String get authSignOutTooltip => 'تسجيل الخروج';

  @override
  String get coursesTitle => 'المقررات الدراسية';

  @override
  String get coursesEmptyTitle => 'لا توجد مقررات متاحة حاليًا';

  @override
  String get coursesEmptySubtitle => 'ستظهر المقررات الدراسية هنا فور إضافتها.';

  @override
  String get coursesJoinTitle => 'انضم إلى هذا المقرر';

  @override
  String get coursesJoinSubtitle =>
      'انضم إلى المقرر لعرض موضوعات المنهج ورفع المحاضرات ومتابعة تقدمك.';

  @override
  String get coursesJoinButton => 'الانضمام إلى المقرر';

  @override
  String get coursesTopicsSectionTitle => 'موضوعات المقرر';

  @override
  String get coursesTopicsEmpty => 'لا توجد موضوعات مسجلة لهذا المقرر بعد.';

  @override
  String get coursesLecturesSectionTitle => 'المحاضرات';

  @override
  String get coursesLecturesEmpty => 'لم يتم رفع أي محاضرات في هذا المقرر بعد.';

  @override
  String get coursesUploadLectureButton => 'رفع محاضرة';

  @override
  String get lecturesUploadTitle => 'رفع محاضرة جديدة';

  @override
  String get lecturesTitleLabel => 'عنوان المحاضرة';

  @override
  String get lecturesTitleRequiredError => 'يرجى إدخال عنوان المحاضرة.';

  @override
  String get lecturesPickFileButton => 'اختيار ملف (PDF أو شرائح أو صوت)';

  @override
  String get lecturesNoFileSelectedError => 'يرجى اختيار ملف المحاضرة أولًا.';

  @override
  String lecturesSelectedFileLabel(String fileName) {
    return 'الملف المختار: $fileName';
  }

  @override
  String get lecturesSupportedFormatsHint =>
      'الصيغ المدعومة: PDF, PPT, PPTX, M4A, MP3, FLAC, WAV, AAC (بحد أقصى 50 ميجابايت).';

  @override
  String get lecturesSubmitUploadButton => 'بدء الرفع والمعالجة';

  @override
  String lecturesUploadingProgress(int percent) {
    return 'جارٍ رفع الملف... $percent%';
  }

  @override
  String get lecturesStatusPending => 'في قائمة الانتظار';

  @override
  String get lecturesStatusProcessing => 'جارٍ المعالجة';

  @override
  String get lecturesStatusDone => 'جاهزة';

  @override
  String get lecturesStatusFailed => 'فشلت المعالجة';

  @override
  String get lecturesSourcePdf => 'ملف PDF';

  @override
  String get lecturesSourceSlides => 'شرائح عرض';

  @override
  String get lecturesSourceAudio => 'تسجيل صوتي';

  @override
  String get lecturesProcessingCardTitle => 'حالة معالجة المحاضرة';

  @override
  String get lecturesProcessingPendingBody =>
      'تم استلام المحاضرة وفي انتظار بدء المعالجة في الخادم...';

  @override
  String get lecturesProcessingRunningBody =>
      'يقوم الخادم الآن باستخراج النص وتصنيف المقاطع حسب موضوعات المقرر...';

  @override
  String get lecturesProcessingFailedBody =>
      'تعذرت معالجة هذه المحاضرة. يرجى التحقق من الملف والمحاولة مجددًا.';

  @override
  String get lecturesRefreshStatusButton => 'تحديث الحالة';

  @override
  String get lecturesChunksSectionTitle => 'مقاطع المحاضرة المصنفة بالموضوعات';

  @override
  String get lecturesChunksEmpty => 'لا توجد مقاطع نصية مستخرجة لهذه المحاضرة.';

  @override
  String get lecturesChunkUntagged => 'غير مصنف';

  @override
  String lecturesChunkSlideLabel(int slideNo) {
    return 'شريحة $slideNo';
  }

  @override
  String lecturesChunkConfidenceLabel(int percent) {
    return 'ثقة التصنيف $percent%';
  }

  @override
  String get lecturesChunkReadMore => 'قراءة المزيد';

  @override
  String get lecturesChunkReadLess => 'عرض أقل';

  @override
  String get lecturesTopicSheetClose => 'إغلاق';
}
