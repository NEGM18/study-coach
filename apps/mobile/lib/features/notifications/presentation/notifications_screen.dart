import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/notifications/presentation/notice_text.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The student's notices: lecture ready or failed, plan updated, exam soon.
/// Unread ones are marked; opening one marks it read and opens its screen.
class NotificationsScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final feed = ref.watch(notificationsProvider);
    final unread = feed.value?.unreadCount ?? 0;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(
            title: l10n.notifications,
            trailing: unread == 0
                ? null
                : TextButton(
                    onPressed: () async {
                      final isSaved = await ref
                          .read(notificationsProvider.notifier)
                          .markAllRead();
                      if (!isSaved && context.mounted) {
                        showAppSnack(context, l10n.saveFailed);
                      }
                    },
                    child: Text(l10n.markAllRead),
                  ),
          ),
          Expanded(
            child: switch (feed) {
              AsyncData(:final value) => _NoticeList(feed: value),
              AsyncError() => ErrorView(
                onRetry: () =>
                    ref.read(notificationsProvider.notifier).reload(),
              ),
              _ => const LoadingView(),
            },
          ),
        ],
      ),
    );
  }
}

class _NoticeList extends ConsumerWidget {
  const new({required this.feed});

  final NoticeFeed feed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isArabic = isArabicContext(context);
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    final names = <int, String>{
      for (final course in courses)
        course.id: course.displayName(isArabic: isArabic),
    };
    final now = DateTime.now();
    Future<void> reload() => ref.read(notificationsProvider.notifier).reload();
    if (feed.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          children: <Widget>[
            EmptyState(
              icon: Icons.notifications_none_rounded,
              title: l10n.noticesEmptyTitle,
              body: feed.isAvailable
                  ? l10n.noticesEmptyBody
                  : l10n.noticesUnavailable,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 20),
        children: <Widget>[
          for (final notice in feed.items)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: NoticeCard(
                notice: notice,
                text: noticeText(
                  notice,
                  l10n,
                  today: now,
                  courseName: names[notice.courseId],
                ),
                age: noticeAge(notice.createdAt, now, l10n),
                onTap: () {
                  unawaited(
                    ref.read(notificationsProvider.notifier).open(notice),
                  );
                  unawaited(context.push(notice.route));
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// One notice in the list.
class NoticeCard extends StatelessWidget {
  const new({
    required this.notice,
    required this.text,
    required this.age,
    required this.onTap,
    super.key,
  });

  final AppNotice notice;
  final NoticeText text;
  final String age;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (icon, color) = switch (notice.kind) {
      NoticeKind.lectureReady => (
        Icons.check_circle_rounded,
        AppColors.success,
      ),
      NoticeKind.lectureFailed => (
        Icons.error_outline_rounded,
        AppColors.danger,
      ),
      NoticeKind.planUpdated => (Icons.sync_rounded, AppColors.primary),
      NoticeKind.examSoon => (Icons.event_rounded, AppColors.warning),
    };
    return GlassCard(
      borderColor: notice.isRead
          ? null
          : AppColors.primary.withValues(alpha: 0.5),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          IconTile(icon: icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(text.title, style: textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  text.body,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  age,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!notice.isRead)
            Container(
              key: const ValueKey<String>('unread-dot'),
              width: 8,
              height: 8,
              margin: const EdgeInsetsDirectional.only(top: 6),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
