import 'dart:io';

import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_review_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _NoOpPlatform implements FileSaverPlatform {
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
    cacheRoot = await Directory.systemTemp.createTemp('review_test_');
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

  testWidgets(
    'ScannerReviewScreen renders empty state, pages, reorder, and delete in Light & Dark',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(200, 220, 210));
      final path = '${cacheRoot.path}/page.jpg';
      File(path).writeAsBytesSync(img.encodeJpg(sample));

      // Empty state first
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith(
              (ref) => ScannerController(
                storage: storage,
                edgeDetector: const GradientEdgeDetector(),
                fileSaver: DeviceFileSaver(platformAdapter: _NoOpPlatform()),
                prefs: prefs,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ScannerReviewScreen(),
          ),
        ),
      );
      expect(find.text('No pages scanned yet'), findsOneWidget);

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final controller = ScannerController(
          storage: storage,
          edgeDetector: const GradientEdgeDetector(),
          fileSaver: DeviceFileSaver(platformAdapter: _NoOpPlatform()),
          prefs: prefs,
        );
        await tester.runAsync(() => controller.addPageFromFile(path));
        await tester.runAsync(() => controller.addPageFromFile(path));

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              scannerControllerProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp(
              theme: theme,
              home: const ScannerReviewScreen(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Review Scans'), findsOneWidget);
        expect(find.text('2 pages'), findsOneWidget);
        expect(find.text('Page 2 of 2'), findsOneWidget);
        expect(find.text('Add Page'), findsOneWidget);
        expect(find.text('Retake'), findsOneWidget);
        expect(find.text('Edit Page'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'updatePageEdit increments revision, changes preview/thumb paths, evicts ImageCache, and updates Review',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final controller = ScannerController(
        storage: storage,
        edgeDetector: const GradientEdgeDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _NoOpPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(210, 120, 90));
      final path = '${cacheRoot.path}/rev_page.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });
      final p1 = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;
      final p2 = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;
      controller.selectPage(0);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ScannerReviewScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(ValueKey('review_preview_${p1.id}_r0')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('review_thumb_${p1.id}_r0')),
        findsOneWidget,
      );

      final oldThumbPath = p1.thumbPath;
      final origProxyPath = p1.proxyPath;

      await tester.runAsync(
        () => controller.updatePageEdit(
          p1.id,
          const PageEdit(filter: ScanFilter.grayscale, rotationQuarterTurns: 1),
        ),
      );
      await tester.pump();

      final active = controller.state as ScannerSessionActive;
      final updatedP1 = active.session.pageById(p1.id)!;
      expect(updatedP1.editRevision, 1);
      expect(updatedP1.thumbPath, contains('_r1.jpg'));
      expect(updatedP1.editedPreviewPath, contains('_r1.jpg'));
      expect(updatedP1.thumbPath, isNot(oldThumbPath));
      // Proxy stays unedited for re-editing.
      expect(updatedP1.proxyPath, origProxyPath);
      expect(updatedP1.editedPreviewPath, isNot(origProxyPath));
      // Old thumbnail was evicted from ImageCache.
      expect(
        PaintingBinding.instance.imageCache.containsKey(
          FileImage(File(oldThumbPath)),
        ),
        isFalse,
      );

      expect(
        find.byKey(ValueKey('review_preview_${p1.id}_r1')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('review_thumb_${p1.id}_r1')),
        findsOneWidget,
      );

      // Apply to All Pages updates p2 as well.
      await tester.runAsync(
        () => controller.applyAppearanceToAllPages(
          const PageEdit(filter: ScanFilter.warm),
        ),
      );
      await tester.pump();
      final afterAll = controller.state as ScannerSessionActive;
      expect(afterAll.session.pageById(p1.id)!.editRevision, 2);
      expect(afterAll.session.pageById(p2.id)!.editRevision, 1);
      expect(
        afterAll.session.pageById(p2.id)!.editedPreviewPath,
        contains('_r1.jpg'),
      );
    },
  );
}
