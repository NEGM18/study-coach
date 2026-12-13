import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/demo/demo_mode.dart';

export 'package:study_coach/core/demo/demo_mode.dart' show DemoMode;

/// DEMO MODE: wait this long for the real API before simulating.
const int defaultDemoApiTimeoutMs = 4000;

class AppConfig {
  const new({
    required this.flavor,
    required this.apiBaseUrl,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.demoMode = DemoMode.off,
    this.demoApiTimeout = const Duration(milliseconds: defaultDemoApiTimeoutMs),
  });

  factory fromEnvironment() {
    return AppConfig(
      flavor: const String.fromEnvironment('FLAVOR'),
      apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
      supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
      // DEMO MODE: temporary, see lib/core/demo/demo_mode.dart.
      demoMode: DemoMode.parse(const String.fromEnvironment('DEMO_MODE')),
      // Equals the default only when DEMO_API_TIMEOUT_MS is unset.
      // ignore: avoid_redundant_argument_values
      demoApiTimeout: const Duration(
        milliseconds: int.fromEnvironment(
          'DEMO_API_TIMEOUT_MS',
          defaultValue: defaultDemoApiTimeoutMs,
        ),
      ),
    );
  }

  final String flavor;
  final String apiBaseUrl;
  final String supabaseUrl;
  final String supabaseAnonKey;

  /// DEMO MODE: whether to serve simulated data when the API is slow or down.
  final DemoMode demoMode;

  /// DEMO MODE: how long to wait for the real API before simulating.
  final Duration demoApiTimeout;

  bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;
}

final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});
