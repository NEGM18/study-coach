import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final ar in [true, false]) {
    testWidgets(
      'Course to plan, Arabic = $ar',
      (tester) => exercise(tester, arabic: ar),
    );
  }
}
