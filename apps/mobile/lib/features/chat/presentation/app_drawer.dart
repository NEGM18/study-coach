import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Marks the drawer item that starts a fresh chat instead of navigating.
const String newChatRoute = '#new-chat';

/// Side drawer that reaches every screen from the chat.
class AppDrawer extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final textTheme = Theme.of(context).textTheme;
    final items = <(IconData, String, String?, int)>[
      (Icons.add_comment_outlined, l10n.newChat, newChatRoute, 0),
      (Icons.chat_bubble_outline_rounded, l10n.navChat, null, 0),
      (Icons.calendar_today_rounded, l10n.navPlanFull, '/plan', 0),
      (Icons.bar_chart_rounded, l10n.navProgressFull, '/progress', 0),
      (Icons.menu_book_rounded, l10n.navCourses, '/courses', 0),
      (Icons.upload_rounded, l10n.uploadLecture, '/upload', 0),
      (Icons.checklist_rounded, l10n.navQuizzes, '/quizzes', 0),
      (
        Icons.notifications_none_rounded,
        l10n.notifications,
        '/notifications',
        ref.watch(unreadNoticeCountProvider),
      ),
      (Icons.settings_outlined, l10n.navProfile, '/profile', 0),
    ];
    return Drawer(
      width: 310,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          end: Radius.circular(AppRadius.xl),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 12, 16),
              child: Row(
                children: <Widget>[
                  const AppLogo(size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(l10n.appTitle, style: textTheme.titleMedium),
                        Text(
                          l10n.drawerSubtitle(
                            session.userName,
                            session.selectedCourseIds.length,
                          ),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  RoundIconButton(
                    icon: Icons.close_rounded,
                    size: 40,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                children: <Widget>[
                  for (final (index, (icon, label, route, badge))
                      in items.indexed)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 4),
                      child: ListTile(
                        selected: index == 1,
                        selectedTileColor: const Color(0x2E8B5CF6),
                        selectedColor: AppColors.textPrimary,
                        iconColor: AppColors.textSecondary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        leading: Icon(icon),
                        title: Text(label, style: textTheme.labelLarge),
                        trailing: badge > 0
                            ? StatusPill(
                                label: '$badge',
                                color: AppColors.accent,
                              )
                            : null,
                        onTap: () {
                          Navigator.of(context).pop();
                          if (route == newChatRoute) {
                            ref.read(chatControllerProvider.notifier).newChat();
                          } else if (route != null) {
                            unawaited(context.push(route));
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: AppColors.warning,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.streakDays(session.streakDays),
                          style: textTheme.labelLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const ThinBar(value: 0.66),
                    const SizedBox(height: 8),
                    Text(
                      l10n.minutesLeftToday(20),
                      style: textTheme.bodySmall?.copyWith(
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
    );
  }
}
