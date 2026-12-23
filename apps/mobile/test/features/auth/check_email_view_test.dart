import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:study_coach/features/auth/presentation/check_email_view.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

void main() {
  test('the wait counts down from 60 seconds and stops at 0', () {
    final sent = DateTime(2026, 12, 23, 9);
    expect(resendSecondsLeft(sent, sent), 60);
    expect(resendSecondsLeft(sent, sent.add(const Duration(seconds: 45))), 15);
    expect(resendSecondsLeft(sent, sent.add(const Duration(minutes: 5))), 0);
  });

  testWidgets('resend unlocks after a minute and starts the wait again', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 23, 9);
    var sends = 0;
    Object? failure;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: <Widget>[
              CheckEmailView(
                title: 'Check your email',
                body: 'We sent a link',
                actionLabel: 'Log in',
                onAction: () {},
                clock: () => now,
                onResend: () async {
                  sends++;
                  if (failure case final AuthFailure error) throw error;
                },
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Resend email in 60 s'), findsOneWidget);
    await tester.tap(find.text('Resend email in 60 s'));
    expect(sends, 0);

    now = now.add(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend email'), findsOneWidget);

    await tester.tap(find.text('Resend email'));
    await tester.pump();
    expect(sends, 1);
    expect(find.text('Resend email in 60 s'), findsOneWidget);
    expect(find.text('Sent again. Check your inbox.'), findsOneWidget);

    failure = const AuthFailure(AuthFailureKind.rateLimited);
    now = now.add(const Duration(seconds: 61));
    // Lets the earlier "sent again" message close first.
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Resend email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(sends, 2);
    expect(find.textContaining('Too many emails'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
