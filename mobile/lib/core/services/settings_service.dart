import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists local user preferences (theme mode and haptic feedback).
class SettingsService {
  SettingsService(this._prefs);

  final SharedPreferences _prefs;

  static const String _themeModeKey = 'settings.theme_mode';
  static const String _hapticsKey = 'settings.haptics_enabled';
  static const String _lastTargetPrefix = 'settings.last_target.';

  ThemeMode loadThemeMode() {
    final raw = _prefs.getString(_themeModeKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(_themeModeKey, value);
  }

  bool loadHapticsEnabled() => _prefs.getBool(_hapticsKey) ?? true;

  Future<void> saveHapticsEnabled({required bool enabled}) async {
    await _prefs.setBool(_hapticsKey, enabled);
  }

  String? loadLastTargetFor(String sourceFormat) {
    final key = '$_lastTargetPrefix${sourceFormat.trim().toLowerCase()}';
    return _prefs.getString(key);
  }

  Future<void> saveLastTargetFor(
    String sourceFormat,
    String targetFormat,
  ) async {
    final key = '$_lastTargetPrefix${sourceFormat.trim().toLowerCase()}';
    await _prefs.setString(key, targetFormat.trim().toLowerCase());
  }
}
