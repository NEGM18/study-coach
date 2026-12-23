import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/features/quick_session/data/quick_session_repository.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Opened from the watch after "Do you have 2 minutes?" → Yes. Picks a few
/// questions from the weakest course and starts the quiz straight away.
class QuickSessionScreen extends ConsumerStatefulWidget {
  const new({required this.minutes, super.key});

  final int minutes;

  @override
  ConsumerState<QuickSessionScreen> createState() => _QuickSessionScreenState();
}

class _QuickSessionScreenState extends ConsumerState<QuickSessionScreen> {
  bool _isSignedIn = false;
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAccount());
  }

  /// The watch can open the app cold, before the splash screen restores the
  /// account, so restore it here too.
  void _checkAccount() {
    if (!mounted) {
      return;
    }
    final session = ref.read(sessionProvider);
    final isSignedIn =
        session.isSignedIn || ref.read(authControllerProvider).restore();
    if (!isSignedIn) {
      context.go(session.isOnboarded ? '/welcome' : '/onboarding');
      return;
    }
    setState(() => _isSignedIn = true);
  }

  void _start(QuickSessionTarget target) {
    if (_hasStarted) {
      return;
    }
    _hasStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.go(target.location);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_isSignedIn) {
      return const AppScaffold(body: LoadingView());
    }
    final target = ref.watch(quickSessionTargetProvider(widget.minutes));
    return AppScaffold(
      body: target.when(
        loading: () => _Preparing(l10n: l10n),
        error: (_, _) => ErrorView(
          onRetry: () =>
              ref.invalidate(quickSessionTargetProvider(widget.minutes)),
        ),
        data: (value) {
          _start(value);
          return _Preparing(l10n: l10n);
        },
      ),
    );
  }
}

class _Preparing extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.watch_rounded, size: 56, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(l10n.quickSessionTitle, style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              l10n.quickSessionPreparing,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
