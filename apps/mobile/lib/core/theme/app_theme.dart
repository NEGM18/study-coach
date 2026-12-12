import 'package:material_ui/material_ui.dart';

abstract final class Ink {
  static const navy = Color(0xff17274b);
  static const blue = Color(0xff294edb);
  static const sky = Color(0xffdceaff);
  static const sun = Color(0xffffd75b);
  static const peach = Color(0xffff986f);
  static const mint = Color(0xff9ae4cd);
  static const purple = Color(0xffb8a9ff);
  static const List<Color> covers = [
    sky,
    Color(0xffffe8b2),
    Color(0xffe0d9ff),
    Color(0xffc5f1e6),
    Color(0xffffdccb),
  ];
}

ThemeData coachTheme(Brightness mode) {
  final dark = mode == Brightness.dark;
  final surface = dark ? const Color(0xff11192d) : Colors.white;
  final ink = dark ? const Color(0xfff5f7ff) : Ink.navy;
  final scheme = ColorScheme.fromSeed(seedColor: Ink.blue, brightness: mode)
      .copyWith(
        primary: dark ? const Color(0xffb6c6ff) : Ink.blue,
        onPrimary: dark ? Ink.navy : Colors.white,
        secondary: dark ? Ink.mint : const Color(0xff006b54),
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: dark
            ? const Color(0xffbac4dc)
            : const Color(0xff52617b),
        surfaceContainerLow: dark
            ? const Color(0xff1b2841)
            : const Color(0xfff1f5fc),
        surfaceContainerHighest: dark
            ? const Color(0xff283959)
            : const Color(0xffe6edfe),
        outlineVariant: dark
            ? const Color(0xff3f5174)
            : const Color(0xffdfe6f3),
      );
  const fallback = ['Alexandria'];
  final theme = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Jakarta',
    fontFamilyFallback: fallback,
  );
  TextStyle type(
    double size,
    FontWeight weight, {
    double spacing = 0,
    double height = 1.5,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    fontFamily: 'Jakarta',
    fontFamilyFallback: fallback,
    height: height,
    letterSpacing: spacing,
    color: ink,
  );
  final styles = theme.textTheme.copyWith(
    headlineLarge: type(32, FontWeight.w800, spacing: -0.7, height: 1.35),
    headlineMedium: type(26, FontWeight.w800, spacing: -0.45, height: 1.4),
    titleLarge: type(21, FontWeight.w800, height: 1.45),
    titleMedium: type(17, FontWeight.w700),
    titleSmall: type(14, FontWeight.w700),
    bodyLarge: type(16, FontWeight.w500, height: 1.65),
    bodyMedium: type(15, FontWeight.w500),
    bodySmall: type(
      13,
      FontWeight.w500,
    ).copyWith(color: scheme.onSurfaceVariant),
    labelLarge: type(15, FontWeight.w700),
    labelMedium: type(13, FontWeight.w700),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  const size = Size(48, 54);
  return theme.copyWith(
    textTheme: styles,
    scaffoldBackgroundColor: surface,
    appBarTheme: AppBarThemeData(
      backgroundColor: surface,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: styles.titleMedium,
      toolbarHeight: 64,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      errorMaxLines: 3,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    dividerColor: scheme.outlineVariant,
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: size,
        shape: shape,
        textStyle: styles.labelLarge,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 20,
          vertical: 12,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: size, shape: shape),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: styles.labelLarge,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: scheme.surfaceContainerHighest,
      labelTextStyle: WidgetStatePropertyAll(styles.labelMedium),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}

abstract final class AppTheme {
  static ThemeData get light => coachTheme(Brightness.light);
  static ThemeData get dark => coachTheme(Brightness.dark);
}
