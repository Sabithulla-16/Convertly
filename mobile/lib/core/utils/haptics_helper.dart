import 'package:flutter/services.dart';

/// Centralized haptic feedback helper that respects the user's Settings preference.
abstract final class HapticsHelper {
  static Future<void> light({required bool enabled}) async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
  }

  static Future<void> selection({required bool enabled}) async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  static Future<void> medium({required bool enabled}) async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }
}
