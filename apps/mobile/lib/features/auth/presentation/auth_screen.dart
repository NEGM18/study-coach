import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/features/auth/domain/auth_user.dart';
import 'package:study_coach/features/auth/domain/auth_validators.dart';
import 'package:study_coach/features/auth/presentation/auth_providers.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({this.initialSignUp = false, super.key});

  final bool initialSignUp;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  late bool _isSignUpMode;

  @override
  void initState() {
    super.initState();
    _isSignUpMode = widget.initialSignUp;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }
    final controller = ref.read(authActionControllerProvider.notifier);
    final email = _emailController.text;
    final password = _passwordController.text;
    if (_isSignUpMode) {
      await controller.signUp(email: email, password: password);
    } else {
      await controller.signIn(email: email, password: password);
    }
  }

  String _localizeAuthError(Object error, AppLocalizations l10n) {
    if (error is AuthFailure) {
      return switch (error.kind) {
        AuthFailureKind.invalidCredentials => l10n.authInvalidCredentialsError,
        AuthFailureKind.emailAlreadyInUse => l10n.authEmailInUseError,
        AuthFailureKind.network => l10n.coreErrorNetwork,
        AuthFailureKind.unknown => l10n.coreErrorUnknown,
      };
    }
    return l10n.coreErrorUnknown;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final actionState = ref.watch(authActionControllerProvider);
    final isSubmitting = actionState.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          l10n.authWelcomeHeading,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.authWelcomeSubtitle,
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 20),
                        SegmentedButton<bool>(
                          segments: <ButtonSegment<bool>>[
                            ButtonSegment<bool>(
                              value: false,
                              label: Text(l10n.authLoginTab),
                            ),
                            ButtonSegment<bool>(
                              value: true,
                              label: Text(l10n.authSignUpTab),
                            ),
                          ],
                          selected: <bool>{_isSignUpMode},
                          onSelectionChanged: isSubmitting
                              ? null
                              : (selection) {
                                  setState(() {
                                    _isSignUpMode = selection.first;
                                  });
                                },
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          key: const Key('auth_email_field'),
                          controller: _emailController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: l10n.authEmailLabel,
                            prefixIcon: const Icon(Icons.alternate_email),
                          ),
                          validator: (value) {
                            final issue = AuthValidators.validateEmail(value);
                            return switch (issue) {
                              EmailValidationIssue.empty =>
                                l10n.authEmailRequiredError,
                              EmailValidationIssue.invalidFormat =>
                                l10n.authEmailInvalidError,
                              null => null,
                            };
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const Key('auth_password_field'),
                          controller: _passwordController,
                          enabled: !isSubmitting,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: l10n.authPasswordLabel,
                            prefixIcon: const Icon(Icons.lock_outline),
                          ),
                          validator: (value) {
                            final issue = AuthValidators.validatePassword(
                              value,
                            );
                            return switch (issue) {
                              PasswordValidationIssue.tooShort =>
                                l10n.authPasswordTooShortError,
                              null => null,
                            };
                          },
                        ),
                        if (actionState.hasError) ...<Widget>[
                          const SizedBox(height: 16),
                          Text(
                            _localizeAuthError(actionState.error!, l10n),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          key: const Key('auth_submit_button'),
                          onPressed: isSubmitting ? null : _submit,
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  _isSignUpMode
                                      ? l10n.authSignUpButton
                                      : l10n.authLoginButton,
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
