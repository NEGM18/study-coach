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
}
