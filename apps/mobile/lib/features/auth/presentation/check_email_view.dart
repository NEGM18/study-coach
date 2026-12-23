import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Seconds the student waits before asking for the email again. Supabase
/// limits how often one address may be sent mail; this keeps under it.
const int resendWaitSeconds = 60;

/// Seconds left before "Resend email" works again, counted from [sentAt].
int resendSecondsLeft(DateTime sentAt, DateTime now) {
  final passed = now.difference(sentAt).inSeconds;
  return (resendWaitSeconds - passed).clamp(0, resendWaitSeconds);
}

/// "Check your email" with a resend button that counts down from 60 seconds
/// (slide onb/CheckEmail). [onResend] sends the mail again; it may throw an
/// [AuthFailure], which shows as a snack.
class CheckEmailView extends StatefulWidget {
  const new({
    required this.title,
    required this.body,
    required this.onResend,
    required this.actionLabel,
    required this.onAction,
    this.clock = DateTime.now,
    super.key,
  });

  final String title;
  final String body;
  final Future<void> Function() onResend;
  final String actionLabel;
  final VoidCallback onAction;

  /// The time now; tests pass a fake clock.
  final DateTime Function() clock;

  @override
  State<CheckEmailView> createState() => _CheckEmailViewState();
}

class _CheckEmailViewState extends State<CheckEmailView> {
  late DateTime _sentAt = widget.clock();
  Timer? _tick;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startTicking() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {});
      if (resendSecondsLeft(_sentAt, widget.clock()) == 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isSending = true);
    try {
      await widget.onResend();
      if (!mounted) return;
      _sentAt = widget.clock();
      _startTicking();
      showAppSnack(context, l10n.resendEmailSent);
    } on AuthFailure catch (failure) {
      if (mounted) {
        showAppSnack(
          context,
          failure.kind == AuthFailureKind.rateLimited
              ? l10n.resendEmailTooSoon
              : l10n.resendEmailFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final left = resendSecondsLeft(_sentAt, widget.clock());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 40),
        EmptyState(
          icon: Icons.mark_email_read_outlined,
          title: widget.title,
          body: widget.body,
        ),
        AppButton(label: widget.actionLabel, onPressed: widget.onAction),
        const SizedBox(height: 10),
        AppButton(
          key: const ValueKey<String>('resend-email'),
          label: left > 0 ? l10n.resendEmailIn(left) : l10n.resendEmail,
          kind: AppButtonKind.ghost,
          icon: Icons.refresh_rounded,
          isLoading: _isSending,
          onPressed: left > 0 || _isSending ? null : _resend,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.resendEmailHint,
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}
