import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/api_error_localizer.dart';
import 'package:study_coach/core/widgets/language_toggle_button.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

final FutureProvider<bool?> apiHealthProvider = FutureProvider<bool?>((
  ref,
) async {
  final config = ref.watch(appConfigProvider);
  if (!config.hasApiConfig) {
    return null;
  }
  return await ref.watch(apiClientProvider).checkHealth();
}, retry: (_, _) => null);

class HomeShellScreen extends ConsumerWidget {
  const HomeShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(appConfigProvider);
    final healthState = ref.watch(apiHealthProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Chip(
                    label: Text(l10n.coreFlavorLabel(config.flavor.name)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.homeWelcomeTitle,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.homeWelcomeSubtitle,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          l10n.homeApiStatusTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        healthState.when(
                          loading: () => Row(
                            children: <Widget>[
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(l10n.coreLoadingLabel)),
                            ],
                          ),
                          error: (error, _) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                localizeApiError(error, l10n),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.tonalIcon(
                                onPressed: () =>
                                    ref.invalidate(apiHealthProvider),
                                icon: const Icon(Icons.refresh),
                                label: Text(l10n.coreRetryButton),
                              ),
                            ],
                          ),
                          data: (isHealthy) {
                            if (isHealthy == null) {
                              return Text(l10n.homeApiEmptyConfig);
                            }
                            return Row(
                              children: <Widget>[
                                Icon(
                                  isHealthy
                                      ? Icons.check_circle_outline
                                      : Icons.error_outline,
                                  color: isHealthy
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.error,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    isHealthy
                                        ? l10n.homeApiHealthy
                                        : l10n.coreErrorServer,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: () => ref.invalidate(apiHealthProvider),
                            child: Text(l10n.homeCheckConnectionButton),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
