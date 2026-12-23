import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Shared building blocks of the violet glass design.

/// The dark violet backdrop with two soft glows, used behind every screen.
class AppBackground extends StatelessWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.background),
      child: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -1.15),
                  radius: 1.1,
                  colors: <Color>[
                    Color(0x8C5B2BD9),
                    Color(0x592A1466),
                    Color(0x000E0820),
                  ],
                  stops: <double>[0, 0.45, 0.8],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: AlignmentDirectional.bottomEnd,
                  radius: 0.9,
                  colors: <Color>[Color(0x8C2A1466), Color(0x000E0820)],
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

/// Scaffold with the app background and a safe area.
class AppScaffold extends StatelessWidget {
  const new({
    required this.body,
    this.drawer,
    this.floatingActionButton,
    this.scaffoldKey,
    super.key,
  });

  final Widget body;
  final Widget? drawer;
  final Widget? floatingActionButton;
  final GlobalKey<ScaffoldState>? scaffoldKey;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: AppColors.background,
      drawer: drawer,
      floatingActionButton: floatingActionButton,
      body: AppBackground(child: SafeArea(child: body)),
    );
  }
}

/// Translucent card with a hairline border.
class GlassCard extends StatelessWidget {
  const new({
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(16),
    this.onTap,
    this.borderColor,
    this.color,
    this.radius = AppRadius.lg,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x590A041E), blurRadius: 24),
        ],
      ),
      child: Material(
        color: color ?? AppColors.glass,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(color: borderColor ?? AppColors.glassBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum AppButtonKind { primary, ghost, danger, text }

class AppButton extends StatelessWidget {
  const new({
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = AppButtonKind.primary,
    this.isExpanded = true,
    this.isSmall = false,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonKind kind;
  final bool isExpanded;
  final bool isSmall;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, border) = switch (kind) {
      AppButtonKind.primary => (
        AppColors.primaryStrong,
        Colors.white,
        Colors.transparent,
      ),
      AppButtonKind.ghost => (
        const Color(0x1AFFFFFF),
        AppColors.textPrimary,
        const Color(0x2EFFFFFF),
      ),
      AppButtonKind.danger => (
        const Color(0x24F87171),
        AppColors.danger,
        const Color(0x66F87171),
      ),
      AppButtonKind.text => (
        Colors.transparent,
        AppColors.accent,
        Colors.transparent,
      ),
    };
    final isDisabled = onPressed == null || isLoading;
    final textStyle = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: foreground);
    final content = isLoading
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  style: textStyle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );
    final button = AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: isDisabled && !isLoading ? 0.5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: kind == AppButtonKind.primary
              ? const <BoxShadow>[
                  BoxShadow(color: Color(0x738B5CF6), blurRadius: 24),
                ]
              : null,
        ),
        child: Material(
          color: background,
          shape: StadiumBorder(side: BorderSide(color: border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isDisabled ? null : onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: isSmall ? 40 : 48),
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: isSmall ? 16 : 24,
                ),
                child: Center(widthFactor: 1, heightFactor: 1, child: content),
              ),
            ),
          ),
        ),
      ),
    );
    return isExpanded
        ? SizedBox(width: double.infinity, child: button)
        : button;
  }
}

/// Round glass icon button (back, menu, bell).
class RoundIconButton extends StatelessWidget {
  const new({
    required this.icon,
    required this.onPressed,
    this.size = 48,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Material(
        color: AppColors.glass,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.glassBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 20, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

/// Pill chip used for suggestions, filters and quick actions.
class AppChip extends StatelessWidget {
  const new({
    required this.label,
    this.icon,
    this.onTap,
    this.isSelected = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? const Color(0x478B5CF6) : const Color(0x12FFFFFF),
      shape: StadiumBorder(
        side: BorderSide(
          color: isSelected ? AppColors.primary : const Color(0x29FFFFFF),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(icon, size: 16, color: AppColors.textPrimary),
                  const SizedBox(width: 8),
                ],
                Text(label, style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen title row with a round back button at the start.
class ScreenHeader extends StatelessWidget {
  const new({
    required this.title,
    this.trailing,
    this.onBack,
    this.showBack = true,
    this.backIcon = Icons.arrow_back_rounded,
    super.key,
  });

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;
  final bool showBack;
  final IconData backIcon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 8),
      child: Row(
        children: <Widget>[
          if (showBack) ...<Widget>[
            RoundIconButton(
              icon: backIcon,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed:
                  onBack ??
                  () => context.canPop() ? context.pop() : context.go('/'),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The app mark: a glowing rounded square with an open book and a spark.
class AppLogo extends StatelessWidget {
  const new({this.size = 112, super.key});

  static const String assetPath = 'assets/images/logo.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.26);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: const Color(0x33C4B5FD)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0x808B5CF6),
            blurRadius: size * 0.5,
            spreadRadius: -size * 0.08,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// User initial in a violet orb.
class UserAvatar extends StatelessWidget {
  const new({required this.initial, this.size = 44, super.key});

  final String initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: Alignment(0, -0.3),
          colors: <Color>[Color(0xFFA78BFA), AppColors.primaryStrong],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Color(0x668B5CF6), blurRadius: 16),
        ],
      ),
      child: Text(
        initial,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontSize: size * 0.42),
      ),
    );
  }
}

/// Color for a mastery or readiness value in [0, 1].
Color masteryColor(double? value) {
  if (value == null) {
    return AppColors.textMuted;
  }
  if (value < 0.4) {
    return AppColors.danger;
  }
  if (value < 0.75) {
    return AppColors.warning;
  }
  return AppColors.success;
}

String percent(double value) => '${(value * 100).round()}%';

/// Circular progress ring. A null [value] draws a dashed "no score" ring.
class ProgressRing extends StatelessWidget {
  const new({
    required this.value,
    this.size = 96,
    this.stroke = 10,
    this.center,
    this.color,
    super.key,
  });

  final double? value;
  final double size;
  final double stroke;
  final Widget? center;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final score = value;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: score ?? 0),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, animated, child) => CustomPaint(
          painter: _RingPainter(
            value: score == null ? null : animated,
            stroke: stroke,
            color: color ?? AppColors.primary,
          ),
          child: child,
        ),
        child: Center(
          child:
              center ??
              Text(
                score == null ? '—' : percent(score),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  new({required this.value, required this.stroke, required this.color});

  final double? value;
  final double stroke;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final deflated = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x24FFFFFF);
    final progress = value;
    if (progress == null) {
      const dashes = 28;
      const sweep = 2 * math.pi / dashes;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(deflated, i * sweep, sweep * 0.55, false, track);
      }
      return;
    }
    canvas
      ..drawCircle(rect.center, deflated.width / 2, track)
      ..drawArc(
        deflated,
        -math.pi / 2,
        2 * math.pi * progress.clamp(0, 1),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

/// Thin rounded progress bar.
class ThinBar extends StatelessWidget {
  const new({required this.value, this.color, this.height = 6, super.key});

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => LinearProgressIndicator(
          value: animated,
          minHeight: height,
          backgroundColor: const Color(0x1FFFFFFF),
          color: color ?? AppColors.primary,
        ),
      ),
    );
  }
}

/// A topic row with its mastery bar and level label.
class MasteryRow extends StatelessWidget {
  const new({required this.name, required this.mastery, this.onTap, super.key});

  final String name;
  final double? mastery;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = mastery;
    final color = masteryColor(value);
    final level = value == null
        ? l10n.levelNotStarted
        : value < 0.4
        ? l10n.levelWeak
        : value < 0.75
        ? l10n.levelMedium
        : l10n.levelStrong;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(name, style: textTheme.labelLarge)),
                Icon(
                  value == null ? Icons.circle_outlined : Icons.circle,
                  size: 9,
                  color: color,
                ),
                const SizedBox(width: 6),
                Text(
                  value == null ? level : '$level  ${percent(value)}',
                  style: textTheme.bodySmall?.copyWith(color: color),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ThinBar(value: value ?? 0, color: color, height: 5),
          ],
        ),
      ),
    );
  }
}

/// Small rounded status label.
class StatusPill extends StatelessWidget {
  const new({required this.label, required this.color, this.icon, super.key});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 10,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Square icon tile used at the start of list rows.
class IconTile extends StatelessWidget {
  const new({
    required this.icon,
    this.color = AppColors.accent,
    this.size = 40,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Icon(icon, size: size * 0.48, color: color),
    );
  }
}

/// Colored info / warning / error banner.
class InfoBanner extends StatelessWidget {
  const new({
    required this.text,
    this.title,
    this.color = AppColors.info,
    this.icon = Icons.info_outline_rounded,
    super.key,
  });

  final String? title;
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final heading = title;
    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (heading != null)
                  Text(heading, style: textTheme.titleMedium),
                Text(
                  text,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating "Ask the coach" pill that returns to the chat.
class AskCoachButton extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: AppLocalizations.of(context).askCoach,
      icon: Icons.auto_awesome,
      isExpanded: false,
      onPressed: () => context.go('/'),
    );
  }
}

/// Section heading.
class SectionTitle extends StatelessWidget {
  const new(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 20, bottom: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleLarge),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Centered empty / error state with an icon orb.
class EmptyState extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final button = action;
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 120,
              height: 120,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[Color(0x598B5CF6), Color(0x008B5CF6)],
                ),
              ),
              child: Center(child: IconTile(icon: icon, size: 76)),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (button != null) ...<Widget>[const SizedBox(height: 20), button],
          ],
        ),
      ),
    );
  }
}

/// Loading placeholder.
class LoadingView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

/// Error view with a retry button. Without a connection it is the offline
/// screen instead: try again, or open what is saved on the phone.
class ErrorView extends StatelessWidget {
  const new({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final network = NetworkStatusScope.maybeOf(context);
    if (network != null && network.status.isOffline) {
      return OfflineView(
        onRetry: () {
          network.onCheckNow();
          onRetry();
        },
      );
    }
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: l10n.errorTitle,
      body: l10n.errorBody,
      action: AppButton(
        label: l10n.retry,
        icon: Icons.refresh_rounded,
        isExpanded: false,
        onPressed: onRetry,
      ),
    );
  }
}

/// No connection: what still works, a retry and the way to saved lectures.
class OfflineView extends StatelessWidget {
  const new({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 150,
              height: 150,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[Color(0x33FBBF24), Color(0x00FBBF24)],
                ),
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                size: 64,
                color: AppColors.warning,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l10n.offlineTitle,
              style: textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.offlineBody,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            AppButton(
              label: l10n.retry,
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.openSaved,
              kind: AppButtonKind.ghost,
              onPressed: () => context.push('/saved'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The offline banner the chat shows at the top (design: home/Offline).
class OfflineBanner extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return InfoBanner(
      color: AppColors.warning,
      icon: Icons.wifi_off_rounded,
      title: l10n.offlineBannerTitle,
      text: l10n.offlineBannerBody,
    );
  }
}

void showAppSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
