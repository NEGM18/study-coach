import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';

/// Original line art in the same 200 × 150 coordinate system for every cover.
class CoverArt extends StatelessWidget {
  const new(this.variant, {super.key, this.width = 140});
  final int variant;
  final double width;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(width, width * .75),
        painter: _Cover(variant),
      ),
    ),
  );
}

class _Cover extends CustomPainter {
  new(this.variant);
  final int variant;
  final pen = Paint()
    ..color = Ink.navy
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.7;

  @override
  void paint(Canvas canvas, Size size) {
    final c = canvas
      ..scale(size.width / 200, size.height / 150)
      ..drawOval(
        const Rect.fromLTWH(35, 123, 129, 11),
        Paint()..color = Ink.navy.withValues(alpha: .12),
      )
      ..save()
      ..translate(99, 78)
      ..rotate(-.29);
    final arc = Path()..addArc(const Rect.fromLTWH(-93, -34, 186, 68), .2, 5.7);
    c
      ..drawPath(
        arc,
        Paint()
          ..color = Ink.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      )
      ..restore();
    _star(c, 27, 38, 12, Ink.sun);
    _star(c, 173, 101, 8, Colors.white);
    _star(c, 147, 25, 7, Ink.peach);
    c
      ..drawCircle(const Offset(48, 19), 3, Paint()..color = Ink.blue)
      ..drawCircle(const Offset(178, 53), 4, pen)
      ..save()
      ..translate(100, 80)
      ..rotate(-.12);
    switch (variant % 4) {
      case 0:
        _book(c);
      case 1:
        _laptop(c);
      case 2:
        _stack(c);
      case 3:
        _atom(c);
    }
    c.restore();
  }

  void _shape(Canvas c, Path p, Color color) {
    c
      ..drawPath(p, Paint()..color = color)
      ..drawPath(p, pen);
  }

  void _box(Canvas c, Rect r, Color color, [double radius = 5]) {
    _shape(
      c,
      Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius))),
      color,
    );
  }

  void _star(Canvas c, double x, double y, double r, Color color) {
    final p = Path()..moveTo(x, y - r);
    for (var i = 1; i <= 4; i++) {
      final a = math.pi / 2 * (i - 1);
      p.quadraticBezierTo(x, y, x + r * math.cos(a), y + r * math.sin(a));
    }
    _shape(c, p..close(), color);
  }

  void _book(Canvas c) {
    _shape(
      c,
      Path()
        ..moveTo(-64, -26)
        ..lineTo(-5, -16)
        ..lineTo(60, -31)
        ..lineTo(65, 40)
        ..lineTo(6, 49)
        ..lineTo(-61, 39)
        ..close(),
      Ink.blue,
    );
    for (final side in [-1.0, 1.0]) {
      c
        ..save()
        ..scale(side, 1);
      _shape(
        c,
        Path()
          ..moveTo(0, -22)
          ..quadraticBezierTo(24, -38, 55, -31)
          ..lineTo(56, 32)
          ..quadraticBezierTo(28, 28, 0, 43)
          ..close(),
        Ink.sky,
      );
      _shape(
        c,
        Path()
          ..moveTo(0, -23)
          ..quadraticBezierTo(21, -40, 50, -38)
          ..lineTo(50, 24)
          ..quadraticBezierTo(24, 24, 0, 41)
          ..close(),
        Colors.white,
      );
      for (final y in [-11.0, -2.0, 7.0, 16.0]) {
        c.drawPath(
          Path()
            ..moveTo(10, y)
            ..quadraticBezierTo(24, y - 8, 39, y - 9),
          pen,
        );
      }
      c.restore();
    }
    _shape(
      c,
      Path()
        ..moveTo(-34, -37)
        ..lineTo(-20, -33)
        ..lineTo(-20, 0)
        ..lineTo(-27, -8)
        ..lineTo(-34, -4)
        ..close(),
      Ink.peach,
    );
    c
      ..save()
      ..translate(38, -30)
      ..rotate(.62);
    _box(c, const Rect.fromLTWH(-7, -40, 14, 62), Ink.sun, 2);
    _box(c, const Rect.fromLTWH(-7, -42, 14, 11), Ink.peach, 3);
    _shape(
      c,
      Path()
        ..moveTo(-7, 22)
        ..lineTo(7, 22)
        ..lineTo(0, 39)
        ..close(),
      Colors.white,
    );
    c
      ..drawCircle(const Offset(0, 34), 3, Paint()..color = Ink.navy)
      ..restore();
  }

  void _laptop(Canvas c) {
    _box(c, const Rect.fromLTWH(-55, -42, 110, 79), Ink.blue, 10);
    _box(c, const Rect.fromLTWH(-47, -34, 94, 61), Colors.white);
    _shape(
      c,
      Path()
        ..moveTo(-55, 31)
        ..lineTo(55, 31)
        ..lineTo(68, 42)
        ..lineTo(63, 48)
        ..lineTo(-63, 48)
        ..lineTo(-68, 42)
        ..close(),
      Ink.mint,
    );
    c.drawLine(const Offset(-63, 42), const Offset(63, 42), pen);
    for (final s in [1.0, -1.0]) {
      c
        ..save()
        ..scale(s, 1)
        ..drawPath(
          Path()
            ..moveTo(19, -15)
            ..lineTo(32, -4)
            ..lineTo(19, 7),
          pen..strokeWidth = 5,
        )
        ..restore();
    }
    c.drawLine(const Offset(5, -20), const Offset(-5, 12), pen);
    pen.strokeWidth = 2.7;
    _star(c, 47, -34, 16, Ink.sun);
  }

  void _stack(Canvas c) {
    for (var i = 0; i < 3; i++) {
      c
        ..save()
        ..translate(i == 1 ? 6 : -5, 20.0 - i * 30)
        ..rotate(i == 1 ? 0.2 : 0);
      _box(
        c,
        const Rect.fromLTWH(-52, -10, 104, 31),
        [Ink.blue, Ink.peach, Ink.mint][i],
        12,
      );
      _box(c, const Rect.fromLTWH(-36, -4, 88, 18), Colors.white, 8);
      c
        ..drawLine(const Offset(-28, 5), const Offset(42, 5), pen)
        ..restore();
    }
    _shape(
      c,
      Path()
        ..moveTo(18, -42)
        ..lineTo(33, -42)
        ..lineTo(33, -16)
        ..lineTo(26, -22)
        ..lineTo(18, -16)
        ..close(),
      Ink.sun,
    );
  }

  void _atom(Canvas c) {
    c
      ..drawCircle(Offset.zero, 17, Paint()..color = Ink.peach)
      ..drawCircle(Offset.zero, 17, pen);
    for (var i = 0; i < 3; i++) {
      c
        ..drawOval(const Rect.fromLTWH(-66, -23, 132, 46), pen)
        ..drawCircle(
          const Offset(58, 10),
          8,
          Paint()..color = [Ink.blue, Ink.sun, Ink.mint][i],
        )
        ..drawCircle(const Offset(58, 10), 8, pen)
        ..rotate(math.pi / 3);
    }
  }

  @override
  bool shouldRepaint(_Cover old) => old.variant != variant;
}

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
