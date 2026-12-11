import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/locale/locale_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class LanguageToggleButton extends ConsumerWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeControllerProvider);
    final isArabic = locale.languageCode == 'ar';

    return TextButton.icon(
      onPressed: () =>
          ref.read(localeControllerProvider.notifier).toggleLocale(),
      icon: const Icon(Icons.language),
      label: Text(
        isArabic ? l10n.coreLanguageEnglish : l10n.coreLanguageArabic,
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
      ),
    );
  }
}
