import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/download_service.dart';
import 'package:convertly_mobile/core/services/engine_router.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_converters/local_converters_registry.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/services/remote_engine.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/services/settings_service.dart';
import 'package:convertly_mobile/core/services/wakelock_service.dart';
import 'package:convertly_mobile/data/repositories/formats_repository.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

final appVersionProvider = FutureProvider<String?>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  } on Object {
    return null;
  }
});

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Must be overridden in main()');
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

final healthRepositoryProvider = Provider<HealthRepository>((ref) {
  return ApiHealthRepository(ref.watch(apiClientProvider));
});

final formatsRepositoryProvider = Provider<FormatsRepository>((ref) {
  return ApiFormatsRepository(ref.watch(apiClientProvider));
});

final uploadRepositoryProvider = Provider<UploadRepository>((ref) {
  return ApiUploadRepository(ref.watch(apiClientProvider));
});

final jobsRepositoryProvider = Provider<JobsRepository>((ref) {
  return ApiJobsRepository(ref.watch(apiClientProvider));
});

final settingsServiceProvider = Provider<SettingsService>((ref) {
  return SettingsService(ref.watch(sharedPreferencesProvider));
});

final wakelockServiceProvider = Provider<WakelockService>((ref) {
  return const WakelockService();
});

final fileSaverProvider = Provider<FileSaver>((ref) {
  return DeviceFileSaver();
});

final downloadServiceProvider = Provider<DownloadService>((ref) {
  return DeviceDownloadService(fileSaver: ref.watch(fileSaverProvider));
});

final formatsServiceProvider = Provider<FormatsService>((ref) {
  return FormatsService(
    repository: ref.watch(formatsRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier(ref.watch(settingsServiceProvider));
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._settings) : super(_settings.loadThemeMode());

  final SettingsService _settings;

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await _settings.saveThemeMode(mode);
  }
}

final hapticsEnabledProvider =
    StateNotifierProvider<HapticsEnabledNotifier, bool>((ref) {
      return HapticsEnabledNotifier(ref.watch(settingsServiceProvider));
    });

class HapticsEnabledNotifier extends StateNotifier<bool> {
  HapticsEnabledNotifier(this._settings)
    : super(_settings.loadHapticsEnabled());

  final SettingsService _settings;

  Future<void> setEnabled({required bool enabled}) async {
    state = enabled;
    await _settings.saveHapticsEnabled(enabled: enabled);
  }
}

final serverStatusProvider =
    StateNotifierProvider<ServerStatusNotifier, ServerStatusState>((ref) {
      final notifier = ServerStatusNotifier(
        healthRepository: ref.watch(healthRepositoryProvider),
        formatsService: ref.watch(formatsServiceProvider),
      );
      if (AppConfig.serverToolsEnabled) {
        unawaited(notifier.start());
      }
      return notifier;
    });

final localEngineProvider = Provider<LocalEngine>((ref) {
  final engine = LocalEngine(
    handlers: LocalConvertersRegistry.buildHandlers(),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final remoteEngineProvider = Provider<RemoteEngine>((ref) {
  final engine = RemoteEngine(
    healthRepository: ref.watch(healthRepositoryProvider),
    formatsService: ref.watch(formatsServiceProvider),
    uploadRepository: ref.watch(uploadRepositoryProvider),
    jobsRepository: ref.watch(jobsRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final engineRouterProvider = Provider<EngineRouter>((ref) {
  return EngineRouter(
    localEngine: ref.watch(localEngineProvider),
    remoteEngine: ref.watch(remoteEngineProvider),
    formatsService: ref.watch(formatsServiceProvider),
  );
});

final conversionControllerProvider =
    StateNotifierProvider<ConversionController, ConversionState>((ref) {
      return ConversionController(
        healthRepository: ref.watch(healthRepositoryProvider),
        formatsService: ref.watch(formatsServiceProvider),
        uploadRepository: ref.watch(uploadRepositoryProvider),
        jobsRepository: ref.watch(jobsRepositoryProvider),
        prefs: ref.watch(sharedPreferencesProvider),
        engineRouter: ref.watch(engineRouterProvider),
      );
    });
