import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  const new({
    required this.flavor,
    required this.apiBaseUrl,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  factory fromEnvironment() {
    return const AppConfig(
      flavor: String.fromEnvironment('FLAVOR'),
      apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  final String flavor;
  final String apiBaseUrl;
  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get ready =>
      [apiBaseUrl, supabaseUrl].every((s) {
        final uri = Uri.tryParse(s);
        return uri != null &&
            uri.host.isNotEmpty &&
            (uri.scheme == 'https' ||
                (flavor == 'dev' &&
                    uri.scheme == 'http' &&
                    const [
                      'localhost',
                      '127.0.0.1',
                      '10.0.2.2',
                    ].contains(uri.host)));
      }) &&
      hasSupabaseConfig &&
      flavor.isNotEmpty;

  bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;
}

final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});
