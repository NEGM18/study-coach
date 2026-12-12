import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/strings.dart';

/// Bundled assets keep the first frame independent of the student's connection.
class CoachArt extends StatelessWidget {
  const new({required this.size, super.key});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: Transform.flip(
        flipX: context.arabic,
        child: Image.asset(
          'assets/coach.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: 720,
        ),
      ),
    ),
  );
}

/// The four miniatures share one texture and are drawn a quadrant at a time.
class SubjectArt extends StatelessWidget {
  const new(this.variant, {this.size = 72, super.key});
  final int variant;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: ClipRect(
        child: OverflowBox(
          maxWidth: size * 2,
          maxHeight: size * 2,
          minWidth: size * 2,
          minHeight: size * 2,
          alignment: const [
            Alignment.topLeft,
            Alignment.topRight,
            Alignment.bottomLeft,
            Alignment.bottomRight,
          ][variant % 4],
          child: Image.asset(
            'assets/subjects.png',
            fit: BoxFit.fill,
            cacheWidth: 880,
          ),
        ),
      ),
    ),
  );
}

class Orbit extends StatelessWidget {
  const new({this.bright = false, super.key});
  final bool bright;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Transform.flip(
      flipX: context.arabic,
      child: CustomPaint(
        painter: _OrbitPainter(
          bright: bright,
          dark: context.colors.brightness == Brightness.dark,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _OrbitPainter extends CustomPainter {
  const new({required this.bright, required this.dark});
  final bool bright;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = size.width;
    final radius = h * .47;
    final center = Offset(bright ? w * .80 : w * .5, h * .51);
    final onDark = bright || dark;
    final line = onDark ? Colors.white : Ink.blue;
    final orbit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = line.withValues(alpha: bright ? .22 : .23);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(-.36);
    if (bright) {
      for (final factor in [1.08, 1.4, 1.75]) {
        canvas.drawCircle(
          Offset.zero,
          radius * factor,
          Paint()..color = Colors.white.withValues(alpha: .046),
        );
      }
    } else {
      final oval = Rect.fromCircle(center: Offset.zero, radius: radius * 1.2);
      canvas.drawOval(
        oval,
        Paint()
          ..shader = RadialGradient(
            colors: [
              (dark ? Ink.blue : Ink.purple).withValues(
                alpha: dark ? .65 : .46,
              ),
              (dark ? Ink.blue : Ink.purple).withValues(alpha: 0),
            ],
          ).createShader(oval),
      );
    }
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: bright ? w * .61 : w * .95,
          height: h * .51,
        ),
        orbit,
      )
      ..restore();

    void spark(double x, double y, double r, Color color) {
      final path = Path()
        ..moveTo(0, -r)
        ..quadraticBezierTo(r * .13, -r * .14, r, 0)
        ..quadraticBezierTo(r * .13, r * .14, 0, r)
        ..quadraticBezierTo(-r * .13, r * .14, -r, 0)
        ..quadraticBezierTo(-r * .13, -r * .14, 0, -r);
      canvas.drawPath(path.shift(Offset(w * x, h * y)), Paint()..color = color);
    }

    spark(bright ? .56 : .17, .26, bright ? 8 : 13, Ink.sun);
    spark(
      bright ? .91 : .84,
      .14,
      bright ? 10 : 9,
      onDark ? Colors.white : Ink.blue,
    );
    spark(
      bright ? .53 : .095,
      .67,
      bright ? 5 : 8,
      onDark ? Ink.mint : Ink.purple,
    );
    spark(bright ? .95 : .89, .81, bright ? 7 : 12, Ink.sun);
    canvas
      ..drawCircle(
        Offset(w * (bright ? .64 : .25), h * .10),
        3,
        Paint()..color = Ink.mint,
      )
      ..drawCircle(
        Offset(w * (bright ? .91 : .80), h * .57),
        3,
        Paint()..color = onDark ? Ink.purple : Ink.peach,
      );
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      bright != old.bright || dark != old.dark;
}
