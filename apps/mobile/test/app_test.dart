import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/router/app_router.dart';

void main() {
  testWidgets(
    'starts in Arabic RTL by default and switches cleanly to English LTR',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: StudyCoachApp()));
      await tester.pumpAndSettle();

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.locale, const Locale('ar'));

      final homeContext = tester.element(find.byType(HomePlaceholderScreen));
      expect(Directionality.of(homeContext), TextDirection.rtl);
      expect(find.text('مدرب الدراسة الذكي'), findsOneWidget);
      expect(find.text('مرحباً بك في مدرب الدراسة الذكي'), findsOneWidget);

      await tester.tap(
        find.byKey(HomePlaceholderScreen.languageSwitchButtonKey),
      );
      await tester.pumpAndSettle();

      final updatedMaterialApp = tester.widget<MaterialApp>(
        find.byType(MaterialApp),
      );
      expect(updatedMaterialApp.locale, const Locale('en'));

      final updatedHomeContext = tester.element(
        find.byType(HomePlaceholderScreen),
      );
      expect(Directionality.of(updatedHomeContext), TextDirection.ltr);
      expect(find.text('AI Study Coach'), findsOneWidget);
      expect(find.text('Welcome to AI Study Coach'), findsOneWidget);
    },
  );
}
