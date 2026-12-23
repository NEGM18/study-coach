import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/features/profile/presentation/info_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  testWidgets('help answers the common questions', (tester) async {
    await tester.pumpWidget(_app(const HelpScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Help'), findsOneWidget);
    expect(find.text('How do I add a lecture?'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('What can I ask the coach?'),
      200,
    );
    expect(find.text('What can I ask the coach?'), findsOneWidget);
  });

  testWidgets('privacy says what is collected and sent to Gemini', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const PrivacyScreen()));
    await tester.pumpAndSettle();

    expect(find.text('What the app collects'), findsOneWidget);
    expect(find.textContaining('Gemini'), findsOneWidget);
  });

  testWidgets('privacy reads right to left in Arabic', (tester) async {
    await tester.pumpWidget(
      _app(const PrivacyScreen(), locale: const Locale('ar')),
    );
    await tester.pumpAndSettle();

    final title = tester.element(find.text('التطبيق بيجمع إيه'));
    expect(Directionality.of(title), TextDirection.rtl);
  });
}
