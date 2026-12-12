import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/flow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Alexandria': 'Alexandria',
      'Jakarta': 'PlusJakartaSans',
      'MaterialIcons': 'MaterialIcons-Regular',
    }.entries) {
      final loader = FontLoader(entry.key);
      final file = entry.key == 'MaterialIcons'
          ? File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
          : File('assets/fonts/${entry.value}.ttf');
      if (!file.existsSync()) continue;
      loader.addFont(
        Future.syncValue(ByteData.sublistView(file.readAsBytesSync())),
      );
      await loader.load();
    }
  });
  for (final dark in [false, true]) {
    for (final ar in [true, false]) {
      testWidgets('Capture Arabic = $ar, dark = $dark', (tester) async {
        if (dark) {
          tester.platformDispatcher.platformBrightnessTestValue =
              Brightness.dark;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
        }
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const SizedBox());
        final context = tester.element(find.byType(SizedBox));
        await tester.runAsync(() async {
          for (final (asset, width) in [
            ('assets/coach.png', 720),
            ('assets/completion.png', 480),
            ('assets/subjects.png', 880),
          ]) {
            await precacheImage(
              ResizeImage.resizeIfNeeded(width, null, AssetImage(asset)),
              context,
            );
          }
        });
        await tester.pump();
        await exercise(
          tester,
          arabic: ar,
          capture: (name) async {
            await tester.pumpAndSettle();
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('preview')),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1.5);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File(
                  'build/previews/${dark ? 'dark-' : ''}${ar ? 'ar' : 'en'}-$name.png',
                )
                ..createSync(recursive: true)
                ..writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          },
        );
      });
    }
  }
}
