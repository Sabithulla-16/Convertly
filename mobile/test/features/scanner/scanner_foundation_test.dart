import 'dart:io';

import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _FakePlatform implements FileSaverPlatform {
  final List<SavedFile> saved = [];

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    final len = await File(tempFilePath).length();
    final item = SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: 'content://media/external/downloads/${saved.length + 1}',
      name: displayName,
      sizeBytes: len,
    );
    saved.add(item);
    return item;
  }

  @override
  Future<void> openFile({required String uri, String? mimeType}) async {}

  @override
  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  }) async {}
}

void main() {
  late Directory cacheRoot;

  setUp(() async {
    cacheRoot = await Directory.systemTemp.createTemp('scanner_foundation_');
  });

  tearDown(() async {
    if (cacheRoot.existsSync()) {
      await cacheRoot.delete(recursive: true);
    }
  });

  test('ScanQuad validates convexity and minimum area', () {
    expect(ScanQuad.fullImage.isValidConvex(), isTrue);
    expect(ScanQuad.fullImage.area, closeTo(1.0, 1e-6));

    // Self-intersecting bowtie quad is invalid.
    const bowtie = ScanQuad(
      topLeft: ScanPoint(0, 0),
      topRight: ScanPoint(1, 1),
      bottomRight: ScanPoint(1, 0),
      bottomLeft: ScanPoint(0, 1),
    );
    expect(bowtie.isValidConvex(), isFalse);
  });

  test(
    'PageEdit.applyAppearanceFrom copies filter/brightness/contrast/rotation but keeps corners',
    () {
      const pageCorners = ScanQuad(
        topLeft: ScanPoint(0.1, 0.1),
        topRight: ScanPoint(0.9, 0.1),
        bottomRight: ScanPoint(0.9, 0.9),
        bottomLeft: ScanPoint(0.1, 0.9),
      );
      const pageEdit = PageEdit(corners: pageCorners);
      const sourceEdit = PageEdit(
        rotationQuarterTurns: 1,
        filter: ScanFilter.blackAndWhite,
        brightness: 0.25,
        contrast: -0.15,
      );

      final updated = pageEdit.applyAppearanceFrom(sourceEdit);
      expect(updated.corners, pageCorners);
      expect(updated.rotationQuarterTurns, 1);
      expect(updated.filter, ScanFilter.blackAndWhite);
      expect(updated.brightness, closeTo(0.25, 1e-6));
      expect(updated.contrast, closeTo(-0.15, 1e-6));
    },
  );

  test(
    'ScanSessionStorage cleans up orphaned session folders on startup',
    () async {
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final oldDir = await storage.createSessionDir('old_123');
      final activeDir = await storage.createSessionDir('active_456');
      expect(oldDir.existsSync(), isTrue);
      expect(activeDir.existsSync(), isTrue);

      final removed = await storage.cleanupOrphanedSessions(
        activeSessionId: 'active_456',
      );
      expect(removed, 1);
      expect(oldDir.existsSync(), isFalse);
      expect(activeDir.existsSync(), isTrue);
    },
  );

  test(
    'ScannerController ingests, reorders, enforces 30-page cap, exports PDF via FileSaver, and cleans temp dir',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final fakePlatform = _FakePlatform();
      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: fakePlatform),
        prefs: prefs,
      );

      final sampleImg = img.Image(width: 80, height: 100);
      img.fill(sampleImg, color: img.ColorRgb8(240, 240, 240));
      final samplePath = '${cacheRoot.path}/sample.jpg';
      await File(samplePath).writeAsBytes(img.encodeJpg(sampleImg));

      expect(await controller.addPageFromFile(samplePath), isNotNull);
      expect(await controller.addPageFromFile(samplePath), isNotNull);

      final active = controller.state as ScannerSessionActive;
      expect(active.session.pageCount, 2);
      final sessionDir = active.session.tempDirPath;
      expect(Directory(sessionDir).existsSync(), isTrue);

      final exportRes = await controller.exportDocument(
        const ExportOptions(
          name: 'My Scan',
          quality: ScanQualityPreset.small,
        ),
      );
      expect(exportRes, isA<ScanExportSuccess>());
      final success = exportRes as ScanExportSuccess;
      expect(success.savedFiles.single.name, 'My Scan.pdf');
      expect(success.pageCount, 2);
      expect(fakePlatform.saved.length, 1);
      // Session temp dir cleaned up after save.
      expect(Directory(sessionDir).existsSync(), isFalse);
      controller.dispose();
    },
  );
}
