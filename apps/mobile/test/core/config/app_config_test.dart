import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('parses valid dev, staging, and prod flavors and trims slashes', () {
      final config = AppConfig.parse(
        flavor: ' STAGING ',
        apiBaseUrl: 'https://staging.example.app/api/v1///',
        supabaseUrl: 'https://proj.supabase.co/',
        supabaseAnonKey: 'public-anon-jwt',
      );

      expect(config.flavor, AppFlavor.staging);
      expect(config.apiBaseUrl, 'https://staging.example.app/api/v1');
      expect(config.supabaseUrl, 'https://proj.supabase.co');
      expect(config.supabaseAnonKey, 'public-anon-jwt');
      expect(config.hasApiConfig, isTrue);
      expect(config.hasSupabaseConfig, isTrue);
    });

    test('allows empty config values during offline widget tests', () {
      final config = AppConfig.parse(
        flavor: '',
        apiBaseUrl: '',
        supabaseUrl: '',
        supabaseAnonKey: '',
      );

      expect(config.flavor, AppFlavor.dev);
      expect(config.hasApiConfig, isFalse);
      expect(config.hasSupabaseConfig, isFalse);
    });

    test('rejects API_BASE_URL that does not target /api/v1', () {
      expect(
        () => AppConfig.parse(
          flavor: 'dev',
          apiBaseUrl: 'https://generativelanguage.googleapis.com/v1beta',
          supabaseUrl: '',
          supabaseAnonKey: '',
        ),
        throwsArgumentError,
      );
    });

    test('rejects unknown flavor names', () {
      expect(
        () => AppConfig.parse(
          flavor: 'qa-custom',
          apiBaseUrl: 'http://10.0.2.2:8000/api/v1',
          supabaseUrl: '',
          supabaseAnonKey: '',
        ),
        throwsArgumentError,
      );
    });

    test('rejects privileged or personal access tokens in supabaseAnonKey', () {
      for (final forbidden in <String>[
        'sbp_secret_management_token',
        'sb_secret_12345',
        'my_service_role_key',
      ]) {
        expect(
          () => AppConfig.parse(
            flavor: 'dev',
            apiBaseUrl: 'http://10.0.2.2:8000/api/v1',
            supabaseUrl: 'https://proj.supabase.co',
            supabaseAnonKey: forbidden,
          ),
          throwsStateError,
        );
      }
    });
  });
}
