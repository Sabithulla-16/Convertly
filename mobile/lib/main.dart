import 'dart:async';
import 'dart:developer' as developer;

import 'package:convertly_mobile/app.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;

      FlutterError.onError = (details) {
        if (kReleaseMode) {
          return;
        }
        FlutterError.presentError(details);
        developer.log(
          'FlutterError: ${details.exceptionAsString()}',
          name: 'Convertly',
          error: details.exception,
          stackTrace: details.stack,
        );
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        if (!kReleaseMode) {
          developer.log(
            'Uncaught platform error: $error',
            name: 'Convertly',
            error: error,
            stackTrace: stack,
          );
        }
        return true;
      };

      if (kReleaseMode) {
        ErrorWidget.builder = (_) => const _ReleaseErrorFallback();
      }

      final prefs = await SharedPreferences.getInstance();
      unawaited(ScanSessionStorage().cleanupOrphanedSessions());

      runApp(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const ConvertlyApp(),
        ),
      );
    },
    (error, stack) {
      if (!kReleaseMode) {
        developer.log(
          'Uncaught zone error: $error',
          name: 'Convertly',
          error: error,
          stackTrace: stack,
        );
      }
    },
  );
}

class _ReleaseErrorFallback extends StatelessWidget {
  const _ReleaseErrorFallback();

  @override
  Widget build(BuildContext context) {
    return const Material(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Something went wrong. Please restart the app or try again.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
