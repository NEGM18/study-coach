import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/demo/demo_banner.dart';

AppConfig _config(DemoMode mode) => AppConfig(
  flavor: 'test',
  apiBaseUrl: 'http://10.0.2.2:8000',
  supabaseUrl: '',
  supabaseAnonKey: '',
  demoMode: mode,
);

void main() {
  testWidgets('shows the demo ribbon only when demo mode is on', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_config(DemoMode.fallback)),
        ],
        child: const StudyCoachApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(DemoBanner.bannerKey), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [appConfigProvider.overrideWithValue(_config(DemoMode.off))],
        child: const StudyCoachApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(DemoBanner.bannerKey), findsNothing);
  });
}
