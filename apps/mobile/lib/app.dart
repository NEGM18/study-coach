import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class StudyCoach extends StatelessWidget {
  const new({
    required this.session,
    required this.api,
    this.overrides = const [],
    super.key,
  });
  final Session session;
  final ApiClient api;
  final List<Override> overrides;
  @override
  Widget build(BuildContext context) => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...overrides,
      sessionProvider.overrideWithValue(session),
      apiClientProvider.overrideWithValue(api),
    ],
    child: const StudyCoachApp(),
  );
}

class StudyCoachApp extends ConsumerWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (context) => AppLocalizations.of(context).app,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: ref.watch(localeProvider),
    routerConfig: ref.watch(appRouterProvider),
  );
}

class SetupScreen extends StatelessWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: AppTheme.light,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Builder(
            builder: (context) => Notice(AppLocalizations.of(context).config),
          ),
        ),
      ),
    ),
  );
}
