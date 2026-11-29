import 'package:flutter/foundation.dart';

/// Environment configuration for Convertly.
abstract final class AppConfig {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Base URL for the Convertly FastAPI backend.
  ///
  /// Defaults to `http://10.0.2.2:8000` on Android emulator and
  /// `http://localhost:8000` on iOS simulator / web / desktop when
  /// `--dart-define=API_BASE_URL=...` is not provided.
  static String get apiBaseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl.replaceAll(RegExp(r'/+$'), '');
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }
}
