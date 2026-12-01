import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_record_store.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_record.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MissingFileSaver implements FileSaver {
  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) async {
    throw const LocalUnreadableFileError();
  }

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async => SavedFile(
    displayLocation: 'Downloads/Convertly',
    uri: tempFilePath,
    name: displayName,
    sizeBytes: 0,
  );

  @override
  Future<List<SavedFile>> saveMultipleFiles({
    required List<String> tempFilePaths,
    required String baseDisplayName,
    required String extension,
    required String mimeType,
  }) async => const [];

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) async {}
}

void main() {
  late Directory supportRoot;

  setUp(() async {
    supportRoot = await Directory.systemTemp.createTemp('scan_home_test_');
  });

  tearDown(() async {
    try {
      if (supportRoot.existsSync()) {
        await supportRoot.delete(recursive: true);
      }
    } on Object {
      // Best-effort cleanup.
    }
  });

  test(
    'ScanRecordStore caps at 30 records, cleans old thumbnails, handles corrupt JSON, and keeps saved files on remove',
    () async {
      final store = ScanRecordStore(
        supportDirProvider: () async => supportRoot,
      );

      // Corrupt JSON returns empty gracefully.
      File(
        '${supportRoot.path}/recent_scans.json',
      ).writeAsStringSync('{corrupt');
      expect(await store.loadRecords(), isEmpty);

      final thumbSrc = File('${supportRoot.path}/src_thumb.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      final savedDoc = File('${supportRoot.path}/real_saved.pdf')
        ..writeAsBytesSync([9, 8, 7]);

      for (var i = 0; i < 32; i++) {
        await store.addRecord(
          ScanRecord(
            id: 'rec_$i',
            name: 'Scan $i.pdf',
            format: 'pdf',
            pageCount: 1,
            sizeBytes: 100,
            createdAt: DateTime(2026, 12),
            uri: savedDoc.path,
            displayLocation: 'Downloads/Convertly',
          ),
          sourceThumbPath: thumbSrc.path,
        );
      }

      final loaded = await store.loadRecords();
      expect(loaded.length, 30);
      expect(loaded.first.id, 'rec_31');
      // Oldest 2 records (rec_0, rec_1) and their thumbnails were deleted.
      expect(
        File('${supportRoot.path}/scan_thumbs/rec_0.jpg').existsSync(),
        isFalse,
      );
      expect(
        File('${supportRoot.path}/scan_thumbs/rec_31.jpg').existsSync(),
        isTrue,
      );

      // Removing a record removes its thumbnail but does NOT delete savedDoc.
      await store.removeRecord('rec_31');
      expect(
        File('${supportRoot.path}/scan_thumbs/rec_31.jpg').existsSync(),
        isFalse,
      );
      expect(savedDoc.existsSync(), isTrue);
    },
  );

  testWidgets(
    'ScannerHomeScreen renders empty, list, missing-file dialog in Light, Dark, and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = ScanRecordStore(
        supportDirProvider: () async => supportRoot,
      );

      // Empty state
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scanRecordStoreProvider.overrideWithValue(store),
            fileSaverProvider.overrideWithValue(_MissingFileSaver()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2)),
              child: ScannerHomeScreen(),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      expect(find.text('Scan with Camera'), findsOneWidget);
      expect(find.text('Upload from Gallery'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('No recent scans yet'), 120);
      expect(find.text('No recent scans yet'), findsOneWidget);

      // Add 1 record and verify list + missing-file prompt in Light & Dark
      await tester.runAsync(() async {
        await store.addRecord(
          ScanRecord(
            id: 'r1',
            name: 'Tax Receipt.pdf',
            format: 'pdf',
            pageCount: 3,
            sizeBytes: 4096,
            createdAt: DateTime(2026, 12),
            uri: '/missing/Tax Receipt.pdf',
            displayLocation: 'Downloads/Convertly',
          ),
        );
      });

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final notifier = RecentScansNotifier(store);
        await tester.runAsync(notifier.refresh);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              scanRecordStoreProvider.overrideWithValue(store),
              recentScansProvider.overrideWith((ref) => notifier),
              fileSaverProvider.overrideWithValue(_MissingFileSaver()),
            ],
            child: MaterialApp(
              theme: theme,
              home: const ScannerHomeScreen(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Convertly'), findsOneWidget);
        expect(find.text('Tax Receipt.pdf'), findsOneWidget);
        if (theme.brightness == Brightness.dark) {
          final nameWidget = tester.widget<Text>(find.text('Tax Receipt.pdf'));
          expect(nameWidget.style?.color, AppColors.dark.primaryText);
        }
        await tester.tap(find.text('Tax Receipt.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('File not found'), findsOneWidget);
        expect(find.text('Remove from list'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
    },
  );
}
