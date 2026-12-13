// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/demo/simulated_data_provider.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Corner ribbon shown on every screen while demo mode is on, so nobody
/// mistakes simulated data for live results. It turns the error color once
/// any simulated response has actually been served.
class DemoBanner extends ConsumerWidget {
  const new({required this.child, super.key});

  static const Key bannerKey = ValueKey<String>('demo_mode_banner');

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appConfigProvider).demoMode;
    if (!mode.isEnabled) {
      return child;
    }
    final hasSimulated = ref.watch(simulatedDataProvider);
    final colors = Theme.of(context).colorScheme;
    return Banner(
      key: bannerKey,
      message: AppLocalizations.of(context).demoBannerLabel,
      location: BannerLocation.topEnd,
      color: hasSimulated ? colors.error : colors.tertiary,
      textStyle: TextStyle(
        color: hasSimulated ? colors.onError : colors.onTertiary,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
      child: child,
    );
  }
}
