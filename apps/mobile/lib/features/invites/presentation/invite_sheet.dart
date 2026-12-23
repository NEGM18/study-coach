import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:study_coach/core/data/course_invites.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Opens the "invite classmates" sheet for [course]: its invite code, and
/// buttons to share the link or copy the code.
Future<void> showInviteSheet(BuildContext context, Course course) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => InviteSheet(course: course),
    );

class InviteSheet extends ConsumerWidget {
  const new({required this.course, super.key});

  final Course course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final invite = ref.watch(courseInviteProvider(course.id));
    final name = course.displayName(isArabic: isArabicContext(context));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.glassStrong,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.inviteSheetTitle(name), style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              l10n.inviteSheetBody,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            invite.when(
              loading: () => const Padding(
                padding: EdgeInsetsDirectional.all(24),
                child: LoadingView(),
              ),
              error: (_, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    l10n.inviteLoadFailed,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: l10n.retry,
                    icon: Icons.refresh_rounded,
                    kind: AppButtonKind.ghost,
                    onPressed: () =>
                        ref.invalidate(courseInviteProvider(course.id)),
                  ),
                ],
              ),
              data: (value) => _InviteBody(invite: value, courseName: name),
            ),
          ],
        ),
      ),
    );
  }
}

class _InviteBody extends StatelessWidget {
  const new({required this.invite, required this.courseName});

  final CourseInvite invite;
  final String courseName;

  Future<void> _share(BuildContext context, AppLocalizations l10n) async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: l10n.inviteShareText(courseName, invite.url, invite.code),
        subject: l10n.inviteSheetTitle(courseName),
        // iPad shows the share sheet as a popover anchored here.
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _copy(BuildContext context, AppLocalizations l10n) async {
    await Clipboard.setData(ClipboardData(text: invite.code));
    if (context.mounted) {
      showAppSnack(context, l10n.inviteCopied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final expiresAt = invite.expiresAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GlassCard(
          child: Column(
            children: <Widget>[
              Text(
                l10n.inviteCodeLabel,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              // Codes and links read left to right in Arabic too.
              Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  children: <Widget>[
                    SelectableText(
                      invite.code,
                      key: const ValueKey<String>('invite-code'),
                      style: textTheme.headlineMedium?.copyWith(
                        letterSpacing: 4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invite.url,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (expiresAt != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  l10n.inviteWorksUntil(
                    intl.DateFormat.MMMEd(locale).format(expiresAt),
                  ),
                  key: const ValueKey<String>('invite-expires'),
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Builder(
          builder: (context) => AppButton(
            label: l10n.inviteShare,
            icon: Icons.ios_share_rounded,
            onPressed: () => _share(context, l10n),
          ),
        ),
        const SizedBox(height: 10),
        AppButton(
          label: l10n.inviteCopyCode,
          icon: Icons.copy_rounded,
          kind: AppButtonKind.ghost,
          onPressed: () => _copy(context, l10n),
        ),
      ],
    );
  }
}
