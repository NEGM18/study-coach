import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// One question and its answer, or one titled paragraph.
typedef _Entry = (String title, String body);

/// A page of short titled paragraphs, read from top to bottom.
class _InfoPage extends StatelessWidget {
  const new({required this.title, required this.entries, this.intro});

  final String title;
  final String? intro;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final intro = this.intro;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: title),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
              children: <Widget>[
                if (intro != null) ...<Widget>[
                  Text(
                    intro,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                for (final (heading, body) in entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(bottom: 10),
                    child: GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(heading, style: textTheme.titleSmall),
                          const SizedBox(height: 6),
                          Text(
                            body,
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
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

/// `/help`: short answers to what students ask most.
class HelpScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _InfoPage(
      title: l10n.helpTitle,
      entries: <_Entry>[
        (l10n.helpUploadQ, l10n.helpUploadA),
        (l10n.helpProcessingQ, l10n.helpProcessingA),
        (l10n.helpFailedQ, l10n.helpFailedA),
        (l10n.helpQuizQ, l10n.helpQuizA),
        (l10n.helpPlanQ, l10n.helpPlanA),
        (l10n.helpInviteQ, l10n.helpInviteA),
        (l10n.helpCoachQ, l10n.helpCoachA),
      ],
    );
  }
}

/// `/privacy`: what the app keeps, what it sends where, and the student's
/// choices. Matches the pilot consent text (docs/pilot/README.md).
class PrivacyScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _InfoPage(
      title: l10n.privacyTitle,
      intro: l10n.privacyIntro,
      entries: <_Entry>[
        (l10n.privacyCollectTitle, l10n.privacyCollectBody),
        (l10n.privacyUseTitle, l10n.privacyUseBody),
        (l10n.privacyRecordingsTitle, l10n.privacyRecordingsBody),
        (l10n.privacyChoiceTitle, l10n.privacyChoiceBody),
      ],
    );
  }
}
