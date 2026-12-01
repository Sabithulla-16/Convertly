import 'package:flutter/foundation.dart';

/// Environment configuration for Convertly.
abstract final class AppConfig {
  /// Compile-time switch enabling server-backed conversions and monitoring.
  ///
  /// Defaults to `false` for the offline-only release. Pass
  /// `--dart-define=SERVER_TOOLS=true` to re-enable server tools.
  static const bool serverToolsEnabled = bool.fromEnvironment('SERVER_TOOLS');

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _defaultProductionUrl =
      'https://convertly-api-27k7.onrender.com';

  /// Base URL for the Convertly FastAPI backend.
  ///
  /// In release builds, enforces HTTPS (defaulting to the production HTTPS
  /// endpoint when `--dart-define=API_BASE_URL=...` is omitted).
  /// In debug/profile builds, defaults to `http://10.0.2.2:8000` on Android
  /// and `http://localhost:8000` elsewhere when `--dart-define` is omitted.
  static String get apiBaseUrl => resolveApiBaseUrl(
    envBaseUrl: _envBaseUrl,
    isRelease: kReleaseMode,
    isWeb: kIsWeb,
    platform: defaultTargetPlatform,
  );

  /// Resolves the API base URL for the given environment parameters.
  static String resolveApiBaseUrl({
    required String envBaseUrl,
    required bool isRelease,
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    final trimmed = envBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) {
      if (isRelease && !trimmed.toLowerCase().startsWith('https://')) {
        throw StateError('Release builds require an HTTPS API_BASE_URL.');
      }
      return trimmed;
    }
    if (isRelease) {
      return _defaultProductionUrl;
    }
    if (!isWeb && platform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }
}
