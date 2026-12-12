import 'package:material_ui/material_ui.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

extension CoachContext on BuildContext {
  AppLocalizations get t => AppLocalizations.of(this);
  bool get arabic => Localizations.localeOf(this).languageCode == 'ar';
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get fonts => Theme.of(this).textTheme;
  Duration motion(int ms) => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : Duration(milliseconds: ms);
}
