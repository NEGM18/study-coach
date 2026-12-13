import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/l10n/language_toggle.dart';
import 'package:study_coach/features/onboarding/presentation/onboarding_screens.dart';

void main() {
  testWidgets(
    'opens onboarding in Arabic RTL and switches cleanly to English LTR',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: StudyCoachApp()));
      await tester.pump();

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.locale, const Locale('ar'));
      expect(find.text('مدرب الدراسة الذكي'), findsOneWidget);

      // The splash hands over to onboarding.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 600));

      final onboarding = tester.element(find.byType(OnboardingScreen));
      expect(Directionality.of(onboarding), TextDirection.rtl);
      expect(find.text('ارفع المحاضرة'), findsOneWidget);

      await tester.tap(find.byKey(LanguageToggle.englishKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(updatedApp.locale, const Locale('en'));
      final updated = tester.element(find.byType(OnboardingScreen));
      expect(Directionality.of(updated), TextDirection.ltr);
      expect(find.text('Upload the lecture'), findsOneWidget);
    },
  );
}
