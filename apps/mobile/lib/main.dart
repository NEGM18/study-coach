import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/auth/data/supabase_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.ready) {
    runApp(const SetupScreen());
    return;
  }
  await Supabase.initialize(
    url: AppConfig.supabase,
    publishableKey: AppConfig.anonKey,
    debug: false,
  );
  final session = SupabaseSession(Supabase.instance.client.auth);
  final api = ApiClient(
    AppConfig.api,
    () => session.token,
    unauthorized: () => unawaited(session.signOut()),
  );
  runApp(StudyCoach(session: session, api: api));
}
