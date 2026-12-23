import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// What the microphone is for, which changes the explanation.
enum MicUse {
  /// Recording a whole lecture in class.
  record,

  /// Asking the coach a question by voice.
  voice,
}

const String _explainedKey = 'mic_permission_explained';

/// Before the phone's own permission dialog appears for the first time, a
/// screen says why the app wants the microphone (slide system/Permission).
/// Returns false when the student chose "Not now". Shown once per install;
/// if the phone's settings can't be read, the explanation is skipped and the
/// phone asks as usual.
Future<bool> explainMicOnce(BuildContext context, MicUse use) async {
  final SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } on Object {
    return true;
  }
  if (prefs.getBool(_explainedKey) ?? false) {
    return true;
  }
  if (!context.mounted) {
    return false;
  }
  final isAllowed = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(builder: (_) => MicPermissionScreen(use: use)),
  );
  await prefs.setBool(_explainedKey, true);
  return isAllowed ?? false;
}

/// After the phone said no: how to turn the microphone on, and a way to try
/// again. Returns true when the student wants to try again.
Future<bool> showMicDenied(BuildContext context, MicUse use) async {
  final tryAgain = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => MicPermissionScreen(use: use, isDenied: true),
    ),
  );
  return tryAgain ?? false;
}

/// Why the app needs the microphone, before the phone asks or after it said
/// no. Pops true for "Continue" / "Try again", false for "Not now".
class MicPermissionScreen extends StatelessWidget {
  const new({required this.use, this.isDenied = false, super.key});

  final MicUse use;
  final bool isDenied;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final why = switch (use) {
      MicUse.record => l10n.micWhyRecord,
      MicUse.voice => l10n.micWhyVoice,
    };
    return AppScaffold(
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 48, 24, 24),
        children: <Widget>[
          Center(
            child: IconTile(
              icon: isDenied ? Icons.mic_off_rounded : Icons.mic_rounded,
              size: 88,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            isDenied ? l10n.micDeniedTitle : l10n.micAllowTitle,
            textAlign: TextAlign.center,
            style: textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(
            why,
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          InfoBanner(
            text: isDenied ? l10n.micDeniedSteps : l10n.micOnlyWhenAsked,
            icon: isDenied ? Icons.settings_rounded : Icons.lock_rounded,
          ),
          const SizedBox(height: 24),
          AppButton(
            label: isDenied ? l10n.micTryAgain : l10n.micContinue,
            icon: Icons.mic_rounded,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.micNotNow,
            kind: AppButtonKind.text,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}
