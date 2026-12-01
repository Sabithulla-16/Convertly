import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig.resolveApiBaseUrl', () {
    test('defaults to production HTTPS in release when env is empty', () {
      final url = AppConfig.resolveApiBaseUrl(
        envBaseUrl: '',
        isRelease: true,
        isWeb: false,
        platform: TargetPlatform.android,
      );
      expect(url, startsWith('https://'));
    });

    test('rejects cleartext http:// in release', () {
      expect(
        () => AppConfig.resolveApiBaseUrl(
          envBaseUrl: 'http://example.com',
          isRelease: true,
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        throwsStateError,
      );
    });

    test('allows https:// with trailing slash stripped in release', () {
      final url = AppConfig.resolveApiBaseUrl(
        envBaseUrl: 'https://api.example.com/',
        isRelease: true,
        isWeb: false,
        platform: TargetPlatform.iOS,
      );
      expect(url, 'https://api.example.com');
    });

    test('uses local dev URLs in debug when env is empty', () {
      expect(
        AppConfig.resolveApiBaseUrl(
          envBaseUrl: '',
          isRelease: false,
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        'http://10.0.2.2:8000',
      );
      expect(
        AppConfig.resolveApiBaseUrl(
          envBaseUrl: '',
          isRelease: false,
          isWeb: false,
          platform: TargetPlatform.iOS,
        ),
        'http://localhost:8000',
      );
    });
  });
}
