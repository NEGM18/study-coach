import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/core/theme/theme.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/l10n/generated/strings.dart';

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
      apiProvider.overrideWithValue(api),
    ],
    child: const _App(),
  );
}

class _App extends ConsumerWidget {
  const new();
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (context) => Strings.of(context).app,
    theme: coachTheme(Brightness.light),
    darkTheme: coachTheme(Brightness.dark),
    localizationsDelegates: Strings.localizationsDelegates,
    supportedLocales: Strings.supportedLocales,
    locale: ref.watch(languageProvider),
    routerConfig: ref.watch(routerProvider),
  );
}

class SetupScreen extends StatelessWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    localizationsDelegates: Strings.localizationsDelegates,
    supportedLocales: Strings.supportedLocales,
    theme: coachTheme(Brightness.light),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Builder(
            builder: (context) => Notice(Strings.of(context).config),
          ),
        ),
      ),
    ),
  );
}
