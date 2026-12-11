import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';

void main() {
  group('AppTheme', () {
    test(
      'builds Material 3 light and dark themes with readable Arabic line heights',
      () {
        final light = AppTheme.light();
        final dark = AppTheme.dark();

        expect(light.useMaterial3, isTrue);
        expect(dark.useMaterial3, isTrue);
        expect(light.colorScheme.brightness, Brightness.light);
        expect(dark.colorScheme.brightness, Brightness.dark);
        expect(light.textTheme.bodyLarge?.height, greaterThanOrEqualTo(1.4));
        expect(dark.textTheme.titleMedium?.height, greaterThanOrEqualTo(1.35));
      },
    );
  });
}
