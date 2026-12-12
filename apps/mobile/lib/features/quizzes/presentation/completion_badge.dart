import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/strings.dart';

class CompletionBadge extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      duration: context.motion(510),
      tween: Tween(begin: 0, end: 1),
      curve: Curves.easeOutBack,
      builder: (context, value, badge) => Transform.rotate(
        angle: (1 - value) * -.22,
        child: Transform.scale(scale: .70 + .30 * value, child: badge),
      ),
      child: RepaintBoundary(
        child: Image.asset(
          'assets/completion.png',
          width: 164,
          height: 164,
          cacheWidth: 480,
        ),
      ),
    ),
  );
}
