import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';
import 'package:study_coach/features/lectures/presentation/upload_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// A thin bar on other screens while a lecture is still being sent, so the
/// student sees it keeps going in the background. Tapping opens the upload.
class UploadStatusBanner extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(uploadControllerProvider);
    if (task == null || !task.phase.isActive) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isWaiting = task.phase == UploadPhase.waitingForNetwork;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
      child: GlassCard(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
        onTap: () => context.push('/upload'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  isWaiting ? Icons.wifi_off_rounded : Icons.upload_rounded,
                  size: 18,
                  color: isWaiting ? AppColors.textMuted : AppColors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isWaiting
                        ? l10n.uploadBannerWaiting(task.title)
                        : l10n.uploadBannerSending(
                            task.title,
                            percent(task.progress),
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: task.phase == UploadPhase.finishing ? null : task.progress,
              minHeight: 3,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ],
        ),
      ),
    );
  }
}
