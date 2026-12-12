import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/auth/presentation/auth_screen.dart';

import 'support/fake.dart';

void main() {
  testWidgets(
    'starts in Arabic RTL by default and switches cleanly to English LTR',
    (tester) async {
      await tester.pumpWidget(Fixture().app());
      await tester.pumpAndSettle();

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.locale, const Locale('ar'));

      final homeContext = tester.element(find.byType(AuthScreen));
      expect(Directionality.of(homeContext), TextDirection.rtl);
      expect(find.text('تسجيل الدخول'), findsOneWidget);
      expect(find.text('أهلًا بعودتك'), findsOneWidget);

      await tester.tap(find.byType(LanguageButton));
      await tester.pumpAndSettle();

      final updatedMaterialApp = tester.widget<MaterialApp>(
        find.byType(MaterialApp),
      );
      expect(updatedMaterialApp.locale, const Locale('en'));

      final updatedHomeContext = tester.element(find.byType(AuthScreen));
      expect(Directionality.of(updatedHomeContext), TextDirection.ltr);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );
}
