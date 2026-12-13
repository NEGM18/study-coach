import 'package:material_ui/material_ui.dart';

/// Design tokens from the "Study Coach app screens" design (violet glass).
abstract final class AppColors {
  static const Color background = Color(0xFF0E0820);
  static const Color glowDeep = Color(0xFF2A1466);
  static const Color glowElectric = Color(0xFF5B2BD9);
  static const Color primary = Color(0xFF8B5CF6);
  static const Color primaryStrong = Color(0xFF7C3AED);
  static const Color accent = Color(0xFFC4B5FD);
  static const Color surfaceSolid = Color(0xFF1E1440);
  static const Color sheet = Color(0xFF21173F);

  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFC9C2E8);
  static const Color textMuted = Color(0xFF9D94C4);

  static const Color success = Color(0xFF34D399);
  static const Color warning = Color(0xFFFBBF24);
  static const Color danger = Color(0xFFF87171);
  static const Color info = Color(0xFF60A5FA);

  static const Color glass = Color(0x14FFFFFF);
  static const Color glassStrong = Color(0x1FFFFFFF);
  static const Color glassBorder = Color(0x24FFFFFF);
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;
}

abstract final class AppFonts {
  static const String arabic = 'PlexArabic';
  static const String latin = 'Jakarta';
}

abstract final class AppTheme {
  static ThemeData forLocale(Locale locale) {
    final isArabic = locale.languageCode == 'ar';
    final family = isArabic ? AppFonts.arabic : AppFonts.latin;
    final fallback = <String>[
      if (isArabic) AppFonts.latin else AppFonts.arabic,
    ];

    const colorScheme = ColorScheme.dark(
      primary: AppColors.primary,
      secondary: AppColors.accent,
      onSecondary: AppColors.background,
      tertiary: AppColors.warning,
      onTertiary: AppColors.background,
      error: AppColors.danger,
      onError: Colors.white,
      surface: AppColors.surfaceSolid,
      onSurfaceVariant: AppColors.textSecondary,
      outline: AppColors.glassBorder,
    );

    TextStyle style(double size, FontWeight weight, double height) => TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: AppColors.textPrimary,
    );

    final textTheme = TextTheme(
      displayLarge: style(isArabic ? 33 : 32, FontWeight.w600, 1.35),
      displayMedium: style(40, FontWeight.w600, 1.1),
      headlineMedium: style(isArabic ? 27 : 26, FontWeight.w600, 1.35),
      headlineSmall: style(isArabic ? 23 : 22, FontWeight.w600, 1.4),
      titleLarge: style(isArabic ? 19 : 18, FontWeight.w500, 1.5),
      titleMedium: style(isArabic ? 16 : 15, FontWeight.w600, 1.45),
      bodyLarge: style(isArabic ? 17 : 16, FontWeight.w400, 1.65),
      bodyMedium: style(isArabic ? 15 : 14, FontWeight.w400, 1.6),
      bodySmall: style(isArabic ? 13 : 12, FontWeight.w400, 1.45),
      labelLarge: style(isArabic ? 14 : 13, FontWeight.w500, 1.4),
      labelMedium: style(12, FontWeight.w500, 1.35),
      labelSmall: style(11, FontWeight.w500, 1.3),
    );

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.surfaceSolid,
      dividerColor: AppColors.glassBorder,
      iconTheme: const IconThemeData(color: AppColors.textPrimary, size: 20),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.sheet,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.sheet,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.glass,
        hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: border(AppColors.glassBorder),
        enabledBorder: border(AppColors.glassBorder),
        focusedBorder: border(AppColors.primary, 1.5),
        errorBorder: border(AppColors.danger),
        focusedErrorBorder: border(AppColors.danger, 1.5),
        errorStyle: textTheme.bodySmall?.copyWith(color: AppColors.danger),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primaryStrong
              : AppColors.glassStrong,
        ),
        trackOutlineColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: AppColors.glassStrong,
      ),
    );
  }
}
