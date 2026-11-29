import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps the screen awake during active file uploads and conversions.
///
/// Uses a lightweight platform channel on mobile and safely no-ops on web/tests.
class WakelockService {
  const WakelockService();

  static const MethodChannel _channel = MethodChannel('com.convertly/wakelock');

  Future<void> enable() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('enable');
    } on Object {
      // No-op when native channel is unavailable (e.g. unit/widget tests).
    }
  }

  Future<void> disable() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('disable');
    } on Object {
      // No-op when native channel is unavailable.
    }
  }
}
