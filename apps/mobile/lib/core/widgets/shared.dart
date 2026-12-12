import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/theme/illustration.dart';
import 'package:study_coach/core/widgets/strings.dart';

const gutters = EdgeInsetsDirectional.fromSTEB(20, 16, 20, 28);

class PageWidth extends StatelessWidget {
  const new(this.child, {super.key, this.width = 680});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: AlignmentDirectional.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    ),
  );
}

class LanguageButton extends ConsumerWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    style: TextButton.styleFrom(
      textStyle: context.fonts.titleSmall,
      foregroundColor: context.colors.onSurface,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
    ),
    onPressed: ref.read(localeProvider.notifier).toggleLocale,
    icon: const Icon(Icons.language_rounded, size: 18),
    label: Text(
      context.t.language,
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25),
    ),
  );
}

class Wordmark extends StatelessWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const BookMark(),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            context.t.app,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.fonts.titleLarge?.copyWith(
              letterSpacing: -.9,
              fontSize: 20,
            ),
          ),
        ),
      ],
    ),
  );
}

String failureText(BuildContext context, Object error) {
  final t = context.t;
  return switch (error) {
    ApiException(network: true) => t.offline,
    ApiException(statusCode: 403) => t.access,
    ApiException(statusCode: 404) => t.missing,
    _ => t.failed,
  };
}

class DataView<T> extends StatelessWidget {
  const new(this.value, this.builder, this.retry, {super.key});
  final AsyncValue<T> value;
  final Widget Function(T) builder;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => value.when(
    skipLoadingOnRefresh: true,
    data: builder,
    error: (e, _) => Notice(
      failureText(context, e),
      icon: Icons.cloud_off_outlined,
      onRetry: retry,
    ),
    loading: () => Padding(
      padding: const EdgeInsetsDirectional.all(36),
      child: Center(
        child: CircularProgressIndicator(semanticsLabel: context.t.loading),
      ),
    ),
  );
}

class Notice extends StatelessWidget {
  const new(
    this.text, {
    super.key,
    this.onRetry,
    this.icon = Icons.auto_stories_outlined,
    this.child,
  });
  final String text;
  final IconData icon;
  final VoidCallback? onRetry;
  final Widget? child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(
      horizontal: 12,
      vertical: 32,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 32, color: context.colors.primary),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: context.fonts.bodyMedium,
        ),
        if (onRetry != null)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(context.t.retry),
          ),
        if (child != null) ...[const SizedBox(height: 20), child!],
      ],
    ),
  );
}

class Heading extends StatelessWidget {
  const new(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 20),
    child: Text(label, style: context.fonts.headlineMedium),
  );
}

class StudyTabs extends StatelessWidget {
  const new(this.names, this.index, this.select, {super.key});
  final List<String> names;
  final int index;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 16),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(4),
        child: Row(
          children: [
            for (final (i, name) in names.indexed)
              Expanded(
                child: Semantics(
                  selected: i == index,
                  child: AnimatedContainer(
                    duration: context.motion(160),
                    decoration: BoxDecoration(
                      color: i == index ? context.colors.surface : null,
                      borderRadius: BorderRadius.circular(12),
                      border: i == index
                          ? Border.all(color: context.colors.outlineVariant)
                          : null,
                    ),
                    child: TextButton(
                      onPressed: () => select(i),
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: context.fonts.labelLarge?.copyWith(
                          color: i == index
                              ? context.colors.primary
                              : context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class BadgeIcon extends StatelessWidget {
  const new(this.icon, {super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.all(12),
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, size: 22, color: context.colors.primary),
  );
}

class ActionArea extends StatelessWidget {
  const new(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: AlignmentDirectional.center,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 12),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    ),
  );
}
