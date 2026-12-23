import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// `/session-expired`: the server no longer accepts this account's session
/// (slide onb/Expired). Everything is saved on the server, so signing in
/// again picks up where the student left off.
class SessionExpiredScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final email = ref.watch(sessionProvider).email;
    return AppScaffold(
      body: Center(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsetsDirectional.all(24),
          children: <Widget>[
            EmptyState(
              icon: Icons.lock_clock_rounded,
              title: l10n.sessionExpiredTitle,
              body: email.isEmpty
                  ? l10n.sessionExpiredBody
                  : '${l10n.sessionExpiredBody}\n$email',
            ),
            AppButton(
              label: l10n.sessionExpiredSignIn,
              icon: Icons.login_rounded,
              onPressed: () async {
                await ref.read(authControllerProvider).signOut();
                if (context.mounted) {
                  context.go('/login');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
