import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/offline/saved_lectures.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Lectures whose summary is on the phone, for reading without internet
/// (the "Open saved" button of the offline screen).
class SavedLecturesScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedLecturesProvider);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        children: <Widget>[
          ScreenHeader(title: l10n.savedLecturesTitle),
          Expanded(
            child: saved.when(
              loading: () => const LoadingView(),
              error: (_, _) => ErrorView(
                onRetry: () => ref.invalidate(savedLecturesProvider),
              ),
              data: (lectures) => lectures.isEmpty
                  ? EmptyState(
                      icon: Icons.download_done_rounded,
                      title: l10n.savedLecturesTitle,
                      body: l10n.savedLecturesEmpty,
                    )
                  : ListView.separated(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        20,
                        4,
                        20,
                        24,
                      ),
                      itemCount: lectures.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final lecture = lectures[index];
                        return GlassCard(
                          onTap: () => context.push('/lectures/${lecture.id}'),
                          child: Row(
                            children: <Widget>[
                              IconTile(icon: sourceIcon(lecture.sourceType)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      lecture.displayTitle(
                                        isArabic: isArabicContext(context),
                                      ),
                                      style: textTheme.titleMedium,
                                    ),
                                    Text(
                                      l10n.savedOnPhone,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.success,
                                size: 20,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
