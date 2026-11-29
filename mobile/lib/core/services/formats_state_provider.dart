import 'dart:async';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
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

  Future<void> load({bool forceRefresh = false}) async {
    if (!forceRefresh && _service.currentCatalog != null) {
      state = FormatsLoaded(
        catalog: _service.currentCatalog!,
        isOfflineCache: false,
      );
      return;
    }

    state = const FormatsLoading();
    try {
      final catalog = await _service.refresh();
      state = FormatsLoaded(catalog: catalog, isOfflineCache: false);
    } on AppError catch (e) {
      final cached = _service.loadFromDisk();
      if (cached != null) {
        state = FormatsLoaded(catalog: cached, isOfflineCache: true);
      } else {
        state = FormatsError(e);
      }
    } on Object {
      final cached = _service.loadFromDisk();
      if (cached != null) {
        state = FormatsLoaded(catalog: cached, isOfflineCache: true);
      } else {
        state = const FormatsError(NetworkError());
      }
    }
  }
}

final formatsCatalogProvider =
    StateNotifierProvider<FormatsCatalogNotifier, FormatsCatalogState>((ref) {
      return FormatsCatalogNotifier(ref.watch(formatsServiceProvider));
    });

final filePickerServiceProvider = Provider<FilePickerService>((ref) {
  return DeviceFilePickerService();
});
