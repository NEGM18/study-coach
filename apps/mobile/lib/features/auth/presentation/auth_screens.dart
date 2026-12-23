import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/course_invites.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/domain/auth_models.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/features/auth/presentation/check_email_view.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Accounts live in Supabase Auth when the build has SUPABASE_URL and
/// SUPABASE_ANON_KEY; without them sign-in stays on this device (see
/// DeviceAuthRepository).

/// The message to show for a failed auth call.
String authFailureMessage(AppLocalizations l10n, AuthFailureKind kind) =>
    switch (kind) {
      AuthFailureKind.invalidCredentials => l10n.authInvalidCredentials,
      AuthFailureKind.emailTaken => l10n.authEmailTaken,
      AuthFailureKind.emailNotConfirmed => l10n.authEmailNotConfirmed,
      AuthFailureKind.weakPassword => l10n.authWeakPassword,
      AuthFailureKind.rateLimited => l10n.authRateLimited,
      AuthFailureKind.network => l10n.authNetworkError,
      AuthFailureKind.unknown => l10n.authUnknownError,
    };

bool isValidEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

const int minPasswordLength = 8;

class WelcomeScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Padding(
        padding: const EdgeInsetsDirectional.all(20),
        child: Column(
          children: <Widget>[
            const Spacer(flex: 2),
            const AppLogo(size: 130),
            const SizedBox(height: 32),
            Text(
              l10n.welcomeTitle,
              textAlign: TextAlign.center,
              style: textTheme.displayLarge,
            ),
            const SizedBox(height: 10),
            Text(
              l10n.welcomeBody,
              textAlign: TextAlign.center,
              style: textTheme.bodyLarge?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const Spacer(flex: 3),
            AppButton(
              label: l10n.createAccount,
              onPressed: () => context.push('/signup'),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.haveAccountLogin,
              kind: AppButtonKind.ghost,
              onPressed: () => context.push('/login'),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.termsNote,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _PasswordField extends StatefulWidget {
  const new({required this.controller, this.validator});

  final TextEditingController controller;
  final FormFieldValidator<String>? validator;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _isHidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _isHidden,
      validator: widget.validator,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          onPressed: () => setState(() => _isHidden = !_isHidden),
          icon: Icon(
            _isHidden
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }
}

/// Sign up and log in share one form; [isSignUp] adds the name field.
class AuthFormScreen extends ConsumerStatefulWidget {
  const new({required this.isSignUp, super.key});

  final bool isSignUp;

  @override
  ConsumerState<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends ConsumerState<AuthFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isBusy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _isBusy = true);
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authControllerProvider);
    try {
      final outcome = widget.isSignUp
          ? await auth.signUp(
              name: _name.text,
              email: _email.text,
              password: _password.text,
            )
          : await auth.signIn(email: _email.text, password: _password.text);
      if (mounted) {
        _onOutcome(outcome, l10n);
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        showAppSnack(context, authFailureMessage(l10n, failure.kind));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _onOutcome(AuthOutcome outcome, AppLocalizations l10n) {
    switch (outcome) {
      case AuthOutcome.needsEmailConfirmation:
        context.pushReplacement(
          Uri(
            path: '/check-email',
            queryParameters: <String, String>{'email': _email.text.trim()},
          ).toString(),
        );
      case AuthOutcome.signedInOnDevice:
        showAppSnack(context, l10n.authDeviceOnly);
        context.go(_nextPath());
      case AuthOutcome.signedIn:
        context.go(_nextPath());
    }
  }

  /// Back to an invite opened before sign-in, else the usual next screen.
  String _nextPath() {
    final invite = ref.read(pendingInviteProvider.notifier).take();
    if (invite != null) {
      return inviteRoutePath(invite);
    }
    return widget.isSignUp ? '/setup/courses' : '/';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(
            title: widget.isSignUp ? l10n.createAccount : l10n.login,
          ),
          Expanded(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 20),
                children: <Widget>[
                  if (!widget.isSignUp)
                    Text(
                      l10n.welcomeBack,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  if (widget.isSignUp) ...<Widget>[
                    _FieldLabel(l10n.name),
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? l10n.nameRequired
                          : null,
                    ),
                  ],
                  _FieldLabel(l10n.email),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'name@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (value) {
                      if ((value ?? '').trim().isEmpty) {
                        return l10n.emailRequired;
                      }
                      return isValidEmail(value ?? '')
                          ? null
                          : l10n.emailInvalid;
                    },
                  ),
                  _FieldLabel(l10n.password),
                  _PasswordField(
                    controller: _password,
                    validator: (value) =>
                        (value ?? '').length < minPasswordLength
                        ? l10n.passwordTooShort(minPasswordLength)
                        : null,
                  ),
                  if (!widget.isSignUp)
                    AlignTextButton(
                      label: l10n.forgotPassword,
                      onPressed: () => context.push('/forgot'),
                    ),
                  const SizedBox(height: 24),
                  AppButton(
                    label: widget.isSignUp ? l10n.createAccount : l10n.login,
                    isLoading: _isBusy,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: AppButton(
                      label: widget.isSignUp
                          ? l10n.haveAccountLogin
                          : l10n.noAccountSignUp,
                      kind: AppButtonKind.text,
                      isExpanded: false,
                      onPressed: () => context.pushReplacement(
                        widget.isSignUp ? '/login' : '/signup',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AlignTextButton extends StatelessWidget {
  const new({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerEnd,
    child: AppButton(
      label: label,
      kind: AppButtonKind.text,
      isExpanded: false,
      isSmall: true,
      onPressed: onPressed,
    ),
  );
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _isSent = false;
  bool _isBusy = false;

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    if (!isValidEmail(_email.text)) {
      showAppSnack(context, l10n.emailInvalid);
      return;
    }
    setState(() => _isBusy = true);
    try {
      await ref.read(authControllerProvider).sendPasswordReset(_email.text);
      if (mounted) {
        setState(() => _isSent = true);
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        showAppSnack(context, authFailureMessage(l10n, failure.kind));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: _isSent ? '' : l10n.forgotPasswordTitle),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.all(20),
              children: _isSent
                  ? <Widget>[
                      CheckEmailView(
                        title: l10n.checkEmailTitle,
                        body: l10n.checkEmailBody(_email.text.trim()),
                        actionLabel: l10n.backToLogin,
                        onAction: () => context.pop(),
                        onResend: () => ref
                            .read(authControllerProvider)
                            .sendPasswordReset(_email.text),
                      ),
                    ]
                  : <Widget>[
                      const SizedBox(height: 20),
                      const Center(
                        child: IconTile(
                          icon: Icons.lock_outline_rounded,
                          size: 88,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        l10n.forgotPasswordBody,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      _FieldLabel(l10n.email),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      AppButton(
                        label: l10n.sendLink,
                        isLoading: _isBusy,
                        onPressed: _send,
                      ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `/check-email`: after sign-up, while Supabase waits for the address to be
/// confirmed. The student can ask for the mail again once a minute.
class ConfirmEmailScreen extends ConsumerWidget {
  const new({required this.email, super.key});

  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: Column(
        children: <Widget>[
          const ScreenHeader(title: ''),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.all(20),
              children: <Widget>[
                CheckEmailView(
                  title: l10n.checkEmailTitle,
                  body: l10n.authConfirmEmail(email),
                  actionLabel: l10n.login,
                  onAction: () => context.pushReplacement('/login'),
                  onResend: () => ref
                      .read(authControllerProvider)
                      .resendConfirmation(email),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
