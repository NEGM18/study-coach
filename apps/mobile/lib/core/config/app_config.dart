abstract final class AppConfig {
  static const flavor = String.fromEnvironment('FLAVOR');
  static const api = String.fromEnvironment('API_BASE_URL');
  static const supabase = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String apiRoot(String base) {
    final uri = base.replaceFirst(RegExp(r'/+$'), '');
    return uri.endsWith('/api/v1') ? uri : '$uri/api/v1';
  }

  static bool get ready =>
      [api, supabase].every((s) {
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
      anonKey.isNotEmpty &&
      flavor.isNotEmpty;
}
