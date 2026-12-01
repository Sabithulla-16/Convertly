import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scan_image_processor.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_export_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingPlatform implements FileSaverPlatform {
  final List<SavedFile> saved = [];
  final List<String> opened = [];
  final List<String> shared = [];
  Uint8List? lastSavedBytes;
  AppError? errorToThrow;

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    final bytes = await File(tempFilePath).readAsBytes();
    lastSavedBytes = bytes;
    final item = SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: 'content://media/external/downloads/${saved.length + 1}',
      name: displayName,
      sizeBytes: bytes.length,
    );
    saved.add(item);
    return item;
  }

  @override
  Future<void> openFile({required String uri, String? mimeType}) async {
    opened.add(uri);
  }

  @override
  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  }) async {
    shared.add(uri);
  }
}

void main() {
  late Directory cacheRoot;

  setUp(() async {
    cacheRoot = await Directory.systemTemp.createTemp('export_test_');
  });

  tearDown(() async {
    PaintingBinding.instance.imageCache.clear();
    try {
      if (cacheRoot.existsSync()) {
        await cacheRoot.delete(recursive: true);
      }
    } on Object {
      // Windows may briefly hold FileImage handles.
    }
  });

  test(
    'pdfFormatForImage preserves aspect ratio for Auto and chooses portrait/landscape for A4/Letter',
    () {
      final autoFmt = ScanImageProcessor.pdfFormatForImage(
        imageWidth: 1000,
        imageHeight: 2000,
        pageSize: PdfPageSize.auto,
      );
      expect(autoFmt.width / autoFmt.height, closeTo(0.5, 0.01));

      final a4Landscape = ScanImageProcessor.pdfFormatForImage(
        imageWidth: 1600,
        imageHeight: 900,
        pageSize: PdfPageSize.a4,
      );
      expect(a4Landscape.width, greaterThan(a4Landscape.height));
      expect(a4Landscape.width, closeTo(PdfPageFormat.a4.height, 0.1));
    },
  );

  test(
    'ScannerController exports multi-page JPGs with numbered names and keeps session on failure',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final platform = _RecordingPlatform();
      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: platform),
        prefs: prefs,
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(230, 230, 230));
      final path = '${cacheRoot.path}/page.jpg';
      await File(path).writeAsBytes(img.encodeJpg(sample));

      await controller.addPageFromFile(path);
      await controller.addPageFromFile(path);

      // Failure path preserves session
      platform.errorToThrow = const StorageFullError();
      final failRes = await controller.exportDocument(
        const ExportOptions(name: 'Receipt', format: ScanExportFormat.jpg),
      );
      expect(failRes, isA<ScanExportFailure>());
      expect((failRes as ScanExportFailure).canReduceQuality, isTrue);
      expect(controller.state, isA<ScannerSessionActive>());

      // Retry succeeds and saves numbered JPGs
      platform.errorToThrow = null;
      final okRes = await controller.exportDocument(
        const ExportOptions(name: 'Receipt', format: ScanExportFormat.jpg),
      );
      expect(okRes, isA<ScanExportSuccess>());
      final success = okRes as ScanExportSuccess;
      expect(success.savedFiles.map((f) => f.name).toList(), [
        'Receipt_1.jpg',
        'Receipt_2.jpg',
      ]);
      controller.dispose();
    },
  );

  testWidgets(
    'ScannerExportScreen and ScannerSuccessScreen render in Light, Dark, and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final platform = _RecordingPlatform();
      final saver = DeviceFileSaver(platformAdapter: platform);
      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(230, 230, 230));
      final path = '${cacheRoot.path}/page.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final controller = ScannerController(
          storage: storage,
          edgeDetector: const GradientEdgeDetector(),
          fileSaver: saver,
          prefs: prefs,
        );
        await tester.runAsync(() => controller.addPageFromFile(path));

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              fileSaverProvider.overrideWithValue(saver),
              scannerControllerProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp(
              theme: theme,
              home: const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ScannerExportScreen(),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Save Document'), findsOneWidget);
        expect(
          find.text('Combine all pages into one document.'),
          findsOneWidget,
        );

        const mockSuccess = ScanExportSuccess(
          savedFiles: [
            SavedFile(
              displayLocation: 'Downloads/Convertly',
              uri: 'content://media/external/downloads/1',
              name: 'Scan 2026-12-01.pdf',
              sizeBytes: 2048,
            ),
          ],
          format: ScanExportFormat.pdf,
          pageCount: 1,
          displayName: 'Scan 2026-12-01.pdf',
        );

        final controller2 = ScannerController(
          storage: storage,
          edgeDetector: const GradientEdgeDetector(),
          fileSaver: saver,
          prefs: prefs,
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              fileSaverProvider.overrideWithValue(saver),
              scannerControllerProvider.overrideWith((ref) => controller2),
            ],
            child: MaterialApp(
              theme: theme,
              home: const ScannerSuccessScreen(result: mockSuccess),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Document Saved'), findsNWidgets(2));
        expect(find.text('Saved to Downloads/Convertly'), findsOneWidget);
        expect(find.text('Share Document'), findsOneWidget);
        expect(find.text('Open Document'), findsOneWidget);
        expect(find.text('Scan Another Document'), findsOneWidget);
      }
    },
  );

  test(
    '10-page PDF export merges single-page PDFs on disk and cleans up temp files',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final platform = _RecordingPlatform();
      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: platform),
        prefs: prefs,
      );

      final sample = img.Image(width: 80, height: 100);
      img.fill(sample, color: img.ColorRgb8(240, 240, 240));
      final path = '${cacheRoot.path}/p10.jpg';
      await File(path).writeAsBytes(img.encodeJpg(sample));

      for (var i = 0; i < 10; i++) {
        await controller.addPageFromFile(path);
      }

      final result = await controller.exportDocument(
        const ExportOptions(name: 'TenPager'),
      );
      expect(result, isA<ScanExportSuccess>());
      final success = result as ScanExportSuccess;
      expect(success.pageCount, 10);
      expect(success.savedFiles.single.name, 'TenPager.pdf');
      expect(platform.lastSavedBytes, isNotNull);

      final pdfText = latin1.decode(
        platform.lastSavedBytes!,
        allowInvalid: true,
      );
      expect(pdfText, contains('/Count 10'));
      final leftoverTemp = cacheRoot
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.pdf'));
      expect(leftoverTemp, isEmpty);
      controller.dispose();
    },
  );

  test(
    'Cancelling mid-export preserves session and cleans up temp export files',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final platform = _RecordingPlatform();
      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: platform),
        prefs: prefs,
      );

      final sample = img.Image(width: 80, height: 100);
      img.fill(sample, color: img.ColorRgb8(240, 240, 240));
      final path = '${cacheRoot.path}/pcancel.jpg';
      await File(path).writeAsBytes(img.encodeJpg(sample));

      for (var i = 0; i < 4; i++) {
        await controller.addPageFromFile(path);
      }

      final sessionDir =
          (controller.state as ScannerSessionActive).session.tempDirPath;
      final sub = controller.exportStream.listen((event) {
        if (event is ScanExportInProgress && event.currentPage == 2) {
          controller.cancelExport();
        }
      });

      final result = await controller.exportDocument(
        const ExportOptions(name: 'CancelledDoc'),
      );
      await sub.cancel();

      expect(
        result,
        isA<ScanExportCancelled>(),
        reason: result is ScanExportFailure ? result.friendlyMessage : null,
      );
      expect(controller.state, isA<ScannerSessionActive>());
      final leftoverTemp = Directory(
        sessionDir,
      ).listSync().whereType<File>().where((f) => f.path.endsWith('.pdf'));
      expect(leftoverTemp, isEmpty);
      controller.dispose();
    },
  );

  testWidgets(
    'ScannerExportScreen debounces size estimate and avoids re-estimating on filename edit',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final saver = DeviceFileSaver(platformAdapter: _RecordingPlatform());
      var estimateCalls = 0;

      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: saver,
        prefs: prefs,
        estimateRunner: (options, session) async {
          estimateCalls++;
          return 4096;
        },
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(230, 230, 230));
      final path = '${cacheRoot.path}/est.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
        await controller.addPageFromFile(path);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            fileSaverProvider.overrideWithValue(saver),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ScannerExportScreen(),
          ),
        ),
      );
      await tester.pump();
      // Not called synchronously before debounce elapses.
      expect(estimateCalls, 0);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(estimateCalls, 1);
      expect(find.textContaining('about 4'), findsOneWidget);

      // Editing filename updates summary without triggering another estimate.
      await tester.enterText(find.byType(TextField), 'Invoice 2026');
      await tester.pump(const Duration(milliseconds: 300));
      expect(estimateCalls, 1);
      expect(find.text('Invoice 2026'), findsNWidgets(2));
    },
  );
}
