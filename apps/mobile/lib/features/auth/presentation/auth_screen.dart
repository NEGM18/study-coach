import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/coach_art.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/auth/domain/session.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const new({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  late final controller = AuthController(ref.read(sessionProvider));
  bool hidden = true;
  @override
  void dispose() {
    controller.dispose();
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await controller.submit(name.text, email.text, password.text);
    if (mounted && controller.sent) password.clear();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Wordmark(),
      actions: const [LanguageButton(), SizedBox(width: 8)],
    ),
    body: PageWidth(
      width: 480,
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => AutofillGroup(
          child: Form(
            key: form,
            child: SingleChildScrollView(
              padding: gutters,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (MediaQuery.sizeOf(context).height >= 590)
                    _WelcomeArt(small: controller.registering),
                  Text(
                    controller.registering
                        ? context.t.signup
                        : context.t.welcome,
                    textAlign: TextAlign.center,
                    style: context.fonts.headlineLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    controller.registering
                        ? context.t.registerHint
                        : context.t.loginHint,
                    textAlign: TextAlign.center,
                    style: context.fonts.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  ...fields(context),
                  if (controller.problem != null || controller.sent)
                    message(context),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('submit-auth'),
                    onPressed: controller.busy ? null : submit,
                    child: controller.busy
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  controller.registering
                                      ? context.t.signup
                                      : context.t.signin,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(Icons.arrow_forward_rounded, size: 20),
                            ],
                          ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        controller.registering
                            ? context.t.hasAccount
                            : context.t.newHere,
                      ),
                      TextButton(
                        onPressed: controller.busy
                            ? null
                            : () {
                                form.currentState?.reset();
                                password.clear();
                                controller.toggle();
                              },
                        child: Text(
                          controller.registering
                              ? context.t.signin
                              : context.t.signup,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  List<Widget> fields(BuildContext context) {
    final t = context.t;
    return [
      if (controller.registering) ...[
        TextFormField(
          key: const Key('name'),
          controller: name,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: t.name,
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
          validator: (s) => (s ?? '').trim().isEmpty ? t.missingName : null,
        ),
        const SizedBox(height: 16),
      ],
      TextFormField(
        key: const Key('email'),
        controller: email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: t.email,
          prefixIcon: const Icon(Icons.alternate_email_rounded),
        ),
        validator: (s) =>
            AuthController.validEmail(s ?? '') ? null : t.badEmail,
      ),
      const SizedBox(height: 16),
      TextFormField(
        key: const Key('password'),
        controller: password,
        obscureText: hidden,
        autocorrect: false,
        enableSuggestions: false,
        onFieldSubmitted: (_) => submit(),
        autofillHints: [
          if (controller.registering)
            AutofillHints.newPassword
          else
            AutofillHints.password,
        ],
        decoration: InputDecoration(
          labelText: t.password,
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            tooltip: hidden ? t.reveal : t.hide,
            onPressed: () => setState(() => hidden = !hidden),
            icon: Icon(
              hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
        validator: (s) => controller.registering && (s ?? '').length < 8
            ? t.badPassword
            : (s ?? '').isEmpty
            ? t.missingPassword
            : null,
      ),
    ];
  }

  Widget message(BuildContext context) {
    final t = context.t;
    final text = switch (controller.problem) {
      AuthProblem.invalid => t.incorrect,
      AuthProblem.taken => t.taken,
      AuthProblem.offline => t.offline,
      AuthProblem.slowDown => t.wait,
      AuthProblem.weak => t.weak,
      AuthProblem.failed => t.authFailed,
      AuthProblem.unconfirmed || null => t.verify,
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 12),
        child: Text(
          text,
          style: TextStyle(
            color: controller.sent
                ? context.colors.secondary
                : context.colors.error,
          ),
        ),
      ),
    );
  }
}

class _WelcomeArt extends StatelessWidget {
  const new({required this.small});
  final bool small;
  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final extent = (height * (small ? .18 : .29)).clamp(108.0, 260.0);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 20),
      child: SizedBox(
        height: extent,
        child: Stack(
          alignment: AlignmentDirectional.center,
          children: [
            const Positioned.fill(child: Orbit()),
            TweenAnimationBuilder<double>(
              duration: context.motion(520),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: .92, end: 1),
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: CoachArt(size: extent * .92),
            ),
          ],
        ),
      ),
    );
  }
}
