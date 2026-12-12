import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'support/flow.dart';

void main() {
  for (final ar in [true, false]) {
    testWidgets('Sign in through grading and progress, Arabic = $ar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await exercise(tester, arabic: ar);
    });
  }
}
