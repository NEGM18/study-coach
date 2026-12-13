import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/theme/app_theme.dart';

/// العربية / English segmented switch.
class LanguageToggle extends ConsumerWidget {
  const new({super.key});

  static const Key englishKey = ValueKey<String>('language_toggle_en');
  static const Key arabicKey = ValueKey<String>('language_toggle_ar');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(localeProvider).languageCode;
    Widget option(String label, String value, Key key) {
      final isSelected = code == value;
      return GestureDetector(
        key: key,
        onTap: () =>
            ref.read(localeProvider.notifier).selectLocale(Locale(value)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primaryStrong : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: value == 'ar' ? AppFonts.arabic : AppFonts.latin,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsetsDirectional.all(4),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          option('العربية', 'ar', arabicKey),
          option('English', 'en', englishKey),
        ],
      ),
    );
  }
}
