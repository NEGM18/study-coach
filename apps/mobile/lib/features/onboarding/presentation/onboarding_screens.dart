import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/l10n/language_toggle.dart';
import 'package:study_coach/core/notifications/reminder_sync.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Splash: the logo, the name, and a short loading bar.
class SplashScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) {
        return;
      }
      // A saved Supabase session signs the user straight back in.
      final isRestored = ref.read(authControllerProvider).restore();
      final session = ref.read(sessionProvider);
      final isIn = isRestored || session.isSignedIn;
      // A tapped study reminder opens its own screen after sign-in.
      final reminderRoute = isIn
          ? ref.read(pendingReminderRouteProvider.notifier).take()
          : null;
      context.go(
        isIn
            ? reminderRoute ?? '/'
            : session.isOnboarded
            ? '/welcome'
            : '/onboarding',
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.85, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const AppLogo(size: 150),
              const SizedBox(height: 32),
              Text(l10n.appTitle, style: textTheme.displayLarge),
              const SizedBox(height: 6),
              Text(
                l10n.tagline,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.accent),
              ),
              const SizedBox(height: 28),
              const SizedBox(
                width: 120,
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                  child: LinearProgressIndicator(minHeight: 4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Three onboarding pages with the language switch at the top.
class OnboardingScreen extends ConsumerStatefulWidget {
  const new({super.key});

  static const Key nextKey = ValueKey<String>('onboarding_next');

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish() {
    ref.read(sessionProvider.notifier).finishOnboarding();
    context.go('/welcome');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final pages = <(Widget, String, String)>[
      (const _UploadArt(), l10n.onboard1Title, l10n.onboard1Body),
      (const _QuoteArt(), l10n.onboard2Title, l10n.onboard2Body),
      (const _ReadinessArt(), l10n.onboard3Title, l10n.onboard3Body),
    ];
    final isLast = _index == pages.length - 1;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 0),
            child: Row(
              children: <Widget>[
                const LanguageToggle(),
                const Spacer(),
                AppButton(
                  label: l10n.skip,
                  kind: AppButtonKind.text,
                  isExpanded: false,
                  onPressed: _finish,
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: pages.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) {
                final (art, title, body) = pages[index];
                return Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 24,
                  ),
                  child: Column(
                    children: <Widget>[
                      Expanded(child: Center(child: art)),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: textTheme.displayLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (var i = 0; i < pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsetsDirectional.symmetric(horizontal: 3),
                  width: i == _index ? 24 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _index
                        ? AppColors.primary
                        : AppColors.glassStrong,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 20),
            child: AppButton(
              key: OnboardingScreen.nextKey,
              label: isLast ? l10n.letsStart : l10n.next,
              onPressed: isLast
                  ? _finish
                  : () => _pages.nextPage(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      height: 240,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: <Color>[
            Color(0x998B5CF6),
            Color(0x332A1466),
            Color(0x00000000),
          ],
          stops: <double>[0, 0.6, 1],
        ),
      ),
      child: child,
    );
  }
}

class _UploadArt extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      height: 260,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          const _Orb(child: IconTile(icon: Icons.upload_rounded, size: 120)),
          PositionedDirectional(
            top: 10,
            end: 20,
            child: Transform.rotate(
              angle: 0.15,
              child: const IconTile(icon: Icons.graphic_eq_rounded, size: 60),
            ),
          ),
          PositionedDirectional(
            bottom: 30,
            start: 20,
            child: Transform.rotate(
              angle: -0.15,
              child: const IconTile(icon: Icons.slideshow_rounded, size: 60),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteArt extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Transform.rotate(
          angle: -0.04,
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.fromTheLecture,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
                ),
                const SizedBox(height: 6),
                Text(l10n.onboardQuoteSample, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Transform.rotate(
          angle: 0.03,
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(l10n.onboardQuestionSample, style: textTheme.labelLarge),
                const SizedBox(height: 10),
                GlassCard(
                  radius: AppRadius.md,
                  borderColor: AppColors.primary,
                  color: const Color(0x268B5CF6),
                  padding: const EdgeInsetsDirectional.all(12),
                  child: Text(
                    'D  ·  ${l10n.onboardAnswerSample}',
                    style: textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReadinessArt extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsetsDirectional.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ProgressRing(
            value: 0.62,
            size: 160,
            stroke: 14,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('62%', style: textTheme.displayMedium),
                Text(
                  l10n.readiness,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.basedOnTopics(6, 10),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
