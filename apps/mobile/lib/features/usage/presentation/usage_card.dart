import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/core/widgets/usage_limit_notice.dart';
import 'package:study_coach/features/usage/data/usage_repository.dart';
import 'package:study_coach/features/usage/domain/usage_summary.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// This month's fair-use usage on the profile screen: what is left of each
/// limit and when it resets. Shows nothing while loading, on an error, or
/// when the server reports no usage (demo mode).
class UsageCard extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(usageProvider).value;
    if (summary == null) {
      return const SizedBox.shrink();
    }
    return UsageSummaryView(summary: summary);
  }
}

class UsageSummaryView extends StatelessWidget {
  const new({required this.summary, super.key});

  final UsageSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionTitle(l10n.usageTitle),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final metric in summary.metrics) ...<Widget>[
                _UsageRow(metric: metric),
                const SizedBox(height: 12),
              ],
              Text(
                l10n.usageResetsOn(usageResetDate(context, summary.resetsOn)),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const new({required this.metric});

  final UsageMetric metric;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final limit = metric.limit;
    final used = _count(metric.used);
    final fraction = metric.fraction;
    final color = metric.isUsedUp
        ? AppColors.warning
        : Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                usageMetricLabel(l10n, metric.metric),
                style: textTheme.labelLarge,
              ),
            ),
            Text(
              limit == null
                  ? l10n.usageUnlimited(used)
                  : l10n.usageOfLimit(used, _count(limit)),
              style: textTheme.bodySmall?.copyWith(
                color: metric.isUsedUp ? AppColors.warning : null,
              ),
            ),
          ],
        ),
        if (fraction != null) ...<Widget>[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
        ],
      ],
    );
  }
}

String _count(num value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';
