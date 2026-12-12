import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/auth/data/supabase_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  if (!config.ready) {
    runApp(const SetupScreen());
    return;
  }
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabaseAnonKey,
    debug: false,
  );
  final session = SupabaseSession(Supabase.instance.client.auth);
  final api = ApiClient(
    apiBaseUrl: config.apiBaseUrl,
    tokenGetter: () => session.token,
    unauthorized: () => unawaited(session.signOut()),
  );
  runApp(StudyCoach(session: session, api: api));
}
