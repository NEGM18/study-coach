import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/courses/presentation/library_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import 'fake.dart';

typedef Capture = Future<void> Function(String name);
Future<void> tap(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  if (settle) await tester.pumpAndSettle();
}

Future<void> exercise(
  WidgetTester tester, {
  required bool arabic,
  Capture? capture,
}) async {
  final fake = Fixture()..previousSession = capture != null;
  await tester.pumpWidget(
    RepaintBoundary(key: const Key('preview'), child: fake.app()),
  );
  await tester.pumpAndSettle();
  if (!arabic) await tap(tester, find.byType(LanguageButton));
  final context = tester.element(find.byType(Wordmark));
  expect(
    Directionality.of(context),
    arabic ? TextDirection.rtl : TextDirection.ltr,
  );
  final t = AppLocalizations.of(context);
  await capture?.call('login');
  await tap(tester, find.text(t.signup));
  expect(find.byKey(const Key('name')), findsOneWidget);
  await capture?.call('signup');
  await tap(tester, find.text(t.signin));
  await tester.enterText(
    find.byKey(const Key('email')),
    'test@example.invalid',
  );
  await tester.enterText(find.byKey(const Key('password')), 'test-only');
  await tap(tester, find.byKey(const Key('submit-auth')));
  await capture?.call('library');
  await tap(tester, find.byType(CourseCover));
  await capture?.call('course');
  await tap(tester, find.text(t.topics));
  expect(find.text('Queues'), findsOneWidget);
  await capture?.call('topics');
  await tap(tester, find.text(t.lectures));
  await tap(tester, find.byKey(const Key('open-upload')));
  await tap(tester, find.byKey(const Key('choose-file')));
  await capture?.call('upload');
  await tap(tester, find.byKey(const Key('send-file')), settle: false);
  for (
    var tick = 0;
    tick < 60 && find.text(t.summary).evaluate().isEmpty;
    tick++
  ) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
  expect(fake.uploadBytes, [1, 2, 3]);
  expect(fake.statusCount, greaterThanOrEqualTo(3));
  expect(find.textContaining('Queues follow'), findsOneWidget);
  await capture?.call('summary');
  await tap(tester, find.text(t.excerpts));
  expect(find.text('First in, first out.'), findsOneWidget);
  await capture?.call('excerpts');
  await tap(tester, find.byKey(const Key('open-quiz')));
  await capture?.call('quiz');
  await tap(tester, find.byKey(const Key('choice-0')));
  expect(find.text(t.correct), findsOneWidget);
  expect(fake.attempts.single['selected_index'], 0);
  await capture?.call('grade');
  await tap(tester, find.byKey(const Key('next')));
  expect(find.text('1 / 1'), findsOneWidget);
  await capture?.call('result');
  await tap(tester, find.byKey(const Key('view-plan')));
  expect(find.text(t.review), findsOneWidget);
  await capture?.call('plan');
  await tap(tester, find.text(t.focusStart));
  expect(find.text(t.focusPause), findsOneWidget);
  await capture?.call('timer');
  await tap(tester, find.text(t.focusClose));
  await tap(tester, find.text(t.progress));
  expect(find.text('67%'), findsWidgets);
  await capture?.call('progress');
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  fake.api.close();
}
