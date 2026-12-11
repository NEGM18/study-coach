import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppFlavor {
  dev,
  staging,
  prod;

  static AppFlavor fromName(String raw) {
    final normalized = raw.trim().toLowerCase();
    return switch (normalized) {
      '' || 'dev' || 'development' => AppFlavor.dev,
      'staging' => AppFlavor.staging,
      'prod' || 'production' => AppFlavor.prod,
      _ => throw ArgumentError.value(
        raw,
        'FLAVOR',
        'Unsupported flavor. Expected dev, staging, or prod.',
      ),
    };
  }
}

@immutable
class AppConfig {
  const AppConfig({
    required this.flavor,
    required this.apiBaseUrl,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  factory AppConfig.fromEnvironment() {
    const rawFlavor = String.fromEnvironment('FLAVOR', defaultValue: 'dev');
    const rawApiBaseUrl = String.fromEnvironment('API_BASE_URL');
    const rawSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
    const rawSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

    return AppConfig.parse(
      flavor: rawFlavor,
      apiBaseUrl: rawApiBaseUrl,
      supabaseUrl: rawSupabaseUrl,
      supabaseAnonKey: rawSupabaseAnonKey,
    );
  }

  factory AppConfig.parse({
    required String flavor,
    required String apiBaseUrl,
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) {
    final trimmedKey = supabaseAnonKey.trim();
    if (_isForbiddenSecretKey(trimmedKey)) {
      throw StateError(
        'SUPABASE_ANON_KEY appears to hold a privileged or personal token. '
        'Only the public anon key may be configured in the mobile app.',
      );
    }

    final normalizedApiUrl = _normalizeUrl(apiBaseUrl);
    if (normalizedApiUrl.isNotEmpty && !normalizedApiUrl.endsWith('/api/v1')) {
      throw ArgumentError.value(
        apiBaseUrl,
        'API_BASE_URL',
        'API_BASE_URL must target the /api/v1 endpoint.',
      );
    }

    return AppConfig(
      flavor: AppFlavor.fromName(flavor),
      apiBaseUrl: normalizedApiUrl,
      supabaseUrl: _normalizeUrl(supabaseUrl),
      supabaseAnonKey: trimmedKey,
    );
  }

  final AppFlavor flavor;
  final String apiBaseUrl;
  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get hasApiConfig => apiBaseUrl.isNotEmpty;

  bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static String _normalizeUrl(String value) {
    var trimmed = value.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool _isForbiddenSecretKey(String key) {
    if (key.isEmpty) {
      return false;
    }
    final lower = key.toLowerCase();
    return lower.startsWith('sbp_') ||
        lower.startsWith('sb_secret_') ||
        lower.contains('service_role');
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppConfig &&
            other.flavor == flavor &&
            other.apiBaseUrl == apiBaseUrl &&
            other.supabaseUrl == supabaseUrl &&
            other.supabaseAnonKey == supabaseAnonKey;
  }

  @override
  int get hashCode =>
      Object.hash(flavor, apiBaseUrl, supabaseUrl, supabaseAnonKey);
}

final Provider<AppConfig> appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
