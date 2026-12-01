import 'dart:async';

import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/data/scan_record_store.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_record.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final scanSessionStorageProvider = Provider<ScanSessionStorage>((ref) {
  return ScanSessionStorage();
});

final scanRecordStoreProvider = Provider<ScanRecordStore>((ref) {
  return ScanRecordStore();
});

final edgeDetectorProvider = Provider<EdgeDetector>((ref) {
  return OpenCvEdgeDetector();
});

class RecentScansNotifier extends StateNotifier<AsyncValue<List<ScanRecord>>> {
  RecentScansNotifier(this._store) : super(const AsyncValue.loading()) {
    unawaited(refresh());
  }

  final ScanRecordStore _store;

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final records = await _store.loadRecords();
      if (mounted) state = AsyncValue.data(records);
    } on Object catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> addRecord(
    ScanRecord record, {
    String? sourceThumbPath,
  }) async {
    final next = await _store.addRecord(
      record,
      sourceThumbPath: sourceThumbPath,
    );
    if (mounted) state = AsyncValue.data(next);
  }

  Future<void> removeRecord(String id) async {
    final next = await _store.removeRecord(id);
    if (mounted) state = AsyncValue.data(next);
  }
}

final recentScansProvider =
    StateNotifierProvider<RecentScansNotifier, AsyncValue<List<ScanRecord>>>((
      ref,
    ) {
      return RecentScansNotifier(ref.watch(scanRecordStoreProvider));
    });

final scannerControllerProvider =
    StateNotifierProvider<ScannerController, ScannerSessionState>((ref) {
      return ScannerController(
        storage: ref.watch(scanSessionStorageProvider),
        edgeDetector: ref.watch(edgeDetectorProvider),
        fileSaver: ref.watch(fileSaverProvider),
        prefs: ref.watch(sharedPreferencesProvider),
        onRecordSaved: (record, thumbPath) {
          unawaited(
            ref
                .read(recentScansProvider.notifier)
                .addRecord(record, sourceThumbPath: thumbPath),
          );
        },
      );
    });

final scanExportStateProvider = StreamProvider<ScanExportState>((ref) {
  final controller = ref.watch(scannerControllerProvider.notifier);
  return controller.exportStream;
});
