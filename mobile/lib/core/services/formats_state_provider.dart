import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// UI state for supported formats loading across Home, Tools, and Settings.
sealed class FormatsCatalogState {
  const FormatsCatalogState();
}

final class FormatsLoading extends FormatsCatalogState {
  const FormatsLoading();
}

final class FormatsLoaded extends FormatsCatalogState {
  const FormatsLoaded({
    required this.catalog,
    required this.isOfflineCache,
  });

  final FormatsCatalog catalog;
  final bool isOfflineCache;
}

final class FormatsError extends FormatsCatalogState {
  const FormatsError(this.error);
  final AppError error;
}

class FormatsCatalogNotifier extends StateNotifier<FormatsCatalogState> {
  FormatsCatalogNotifier(this._service) : super(const FormatsLoading()) {
    unawaited(load());
  }

  final FormatsService _service;

  void syncFromService() {
    final current = _service.currentCatalog;
    if (current != null && !current.isSnapshot) {
      state = FormatsLoaded(
        catalog: _service.mergeWithLocalCapabilities(current),
        isOfflineCache: false,
      );
    }
  }

  Future<void> load({bool forceRefresh = false}) async {
    if (!AppConfig.serverToolsEnabled) {
      state = FormatsLoaded(
        catalog: _service.loadFromDiskOrSnapshot(),
        isOfflineCache: false,
      );
      return;
    }

    if (!forceRefresh &&
        _service.currentCatalog != null &&
        !_service.currentCatalog!.isSnapshot) {
      state = FormatsLoaded(
        catalog: _service.mergeWithLocalCapabilities(_service.currentCatalog!),
        isOfflineCache: false,
      );
      return;
    }

    state = const FormatsLoading();
    try {
      final catalog = await _service.refresh();
      state = FormatsLoaded(
        catalog: _service.mergeWithLocalCapabilities(catalog),
        isOfflineCache: false,
      );
    } on AppError catch (_) {
      final fallback = _service.loadFromDiskOrSnapshot();
      state = FormatsLoaded(
        catalog: _service.mergeWithLocalCapabilities(fallback),
        isOfflineCache: true,
      );
    } on Object {
      final fallback = _service.loadFromDiskOrSnapshot();
      state = FormatsLoaded(
        catalog: _service.mergeWithLocalCapabilities(fallback),
        isOfflineCache: true,
      );
    }
  }
}

final formatsCatalogProvider =
    StateNotifierProvider<FormatsCatalogNotifier, FormatsCatalogState>((ref) {
      final service = ref.watch(formatsServiceProvider);
      final notifier = FormatsCatalogNotifier(service);
      if (AppConfig.serverToolsEnabled) {
        ref.listen<ServerStatusState>(serverStatusProvider, (previous, next) {
          if (next is ServerReady && previous is! ServerReady) {
            final current = service.currentCatalog;
            if (current != null && !current.isSnapshot) {
              notifier.syncFromService();
            } else {
              unawaited(notifier.load(forceRefresh: true));
            }
          }
        });
      }
      return notifier;
    });

final filePickerServiceProvider = Provider<FilePickerService>((ref) {
  return DeviceFilePickerService();
});
