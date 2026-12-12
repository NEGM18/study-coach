import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';

class BookMark extends StatelessWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 36,
    child: CustomPaint(painter: _Mark()),
  );
}

class _Mark extends CustomPainter {
  const new();
  @override
  void paint(Canvas c, Size size) {
    c
      ..scale(size.width / 36)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 36, 36),
          const Radius.circular(11),
        ),
        Paint()..color = Ink.blue,
      );
    for (final s in [-1.0, 1.0]) {
      c
        ..save()
        ..translate(18, 18)
        ..scale(s, 1)
        ..drawPath(
          Path()
            ..moveTo(1, -5)
            ..quadraticBezierTo(5, -9, 12, -8)
            ..lineTo(12, 6)
            ..quadraticBezierTo(6, 5, 1, 9)
            ..close(),
          Paint()..color = s > 0 ? Ink.sun : Colors.white,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Mark old) => false;
}
