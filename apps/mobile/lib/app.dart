import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_banner.dart';
import 'package:study_coach/core/l10n/locale_provider.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/notifications/reminder_sync.dart';
import 'package:study_coach/core/offline/offline_sync.dart';
import 'package:study_coach/core/router/app_router.dart';
import 'package:study_coach/core/state/session_expiry.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/features/lectures/presentation/upload_controller.dart';
import 'package:study_coach/features/notifications/presentation/notice_alerts.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

export 'package:study_coach/core/l10n/locale_provider.dart';

class StudyCoachApp extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<StudyCoachApp> createState() => _StudyCoachAppState();
}

class _StudyCoachAppState extends ConsumerState<StudyCoachApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back to the app is when a lost connection has most likely
    // returned: check it, and go on with an upload that waits for it.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(ref.read(connectivityProvider.notifier).checkNow());
        ref.read(uploadControllerProvider.notifier).retryNow();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final router = ref.watch(appRouterProvider);
    ref
      // The server stopped accepting this account's session (a 401).
      ..listen<bool>(sessionExpiryProvider, (previous, isExpired) {
        if (isExpired && previous != true) {
          router.go('/session-expired');
        }
      })
      // Keeps the phone's study reminders in step with the plan, checks for
      // new notices (lecture ready, plan updated) while open, and sends quiz
      // answers given offline once the server answers again.
      ..watch(reminderSyncProvider)
      ..watch(noticeWatcherProvider)
      ..watch(offlineSyncProvider);
    final network = ref.watch(connectivityProvider);

    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.forLocale(locale),
      themeMode: ThemeMode.dark,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
      // DEMO MODE: shows a corner ribbon only when DEMO_MODE is on.
      builder: (context, child) => NetworkStatusScope(
        status: network,
        onCheckNow: () => ref.read(connectivityProvider.notifier).checkNow(),
        child: DemoBanner(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
