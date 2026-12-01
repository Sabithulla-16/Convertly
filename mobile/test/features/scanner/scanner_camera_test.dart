import 'dart:io';

import 'package:camera/camera.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_camera_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCameraAdapter implements ScannerCameraAdapter {
  _FakeCameraAdapter({required this.photoPath});

  final String photoPath;
  bool throwOnCapture = false;
  bool _initialized = false;
  final List<String> callLog = [];

  @override
  bool get isInitialized => _initialized;

  @override
  Future<void> initialize() async {
    _initialized = true;
    callLog.add('initialize');
  }

  @override
  Future<void> setFlashMode(FlashMode mode) async {
    callLog.add('setFlashMode:${mode.name}');
  }

  @override
  Future<String> takePicture() async {
    callLog.add('takePicture');
    if (throwOnCapture) {
      throw CameraException('capture_failed', 'Simulated failure');
    }
    return photoPath;
  }

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.black12);

  @override
  Future<void> dispose() async {
    _initialized = false;
  }
}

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

class _FixedDetector implements EdgeDetector {
  @override
  Future<ScanQuad> detectFromFile(String imagePath) async =>
      ScanQuad.defaultInset;
}

void main() {
  late Directory cacheRoot;
  late String samplePath;

  setUp(() async {
    cacheRoot = await Directory.systemTemp.createTemp('camera_test_');
    final sample = img.Image(width: 60, height: 80);
    img.fill(sample, color: img.ColorRgb8(230, 230, 230));
    samplePath = '${cacheRoot.path}/sample.jpg';
    File(samplePath).writeAsBytesSync(img.encodeJpg(sample));
  });

  tearDown(() async {
    PaintingBinding.instance.imageCache.clear();
    try {
      if (cacheRoot.existsSync()) {
        await cacheRoot.delete(recursive: true);
      }
    } on Object {
      // Ignore Windows FileImage lock.
    }
  });

  testWidgets(
    'Capture applies FlashMode before takePicture, navigates to Crop, and resets on error',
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
        edgeDetector: _FixedDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _NoOpPlatform()),
        prefs: prefs,
      );
      final fakeCam = _FakeCameraAdapter(photoPath: samplePath);
      final navigatedIds = <String>[];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ScannerCameraScreen(
              debugInitialStatus: ScannerCameraStatus.ready,
              cameraAdapterFactory: () async => fakeCam,
              onNavigateToCrop: (id, {isNew = false}) async {
                navigatedIds.add('$id:$isNew');
              },
            ),
          ),
        ),
      );
      await tester.pump();

      // Cycle flash Auto -> Always (On)
      await tester.tap(find.byTooltip('Flash Auto'));
      await tester.pump();
      expect(find.byTooltip('Flash On'), findsOneWidget);

      // Tap capture -> setFlashMode(always) called before takePicture -> navigates to Crop
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('scanner_capture_button')));
        for (var i = 0; i < 100 && navigatedIds.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump();

      expect(
        fakeCam.callLog,
        containsAllInOrder(['setFlashMode:always', 'takePicture']),
      );
      expect(navigatedIds.length, 1);
      expect(navigatedIds.first.endsWith(':true'), isTrue);

      // Simulate takePicture error -> resets processing state & shows Retry
      fakeCam.throwOnCapture = true;
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('scanner_capture_button')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Tap capture to scan a page'), findsOneWidget);
    },
  );

  testWidgets(
    'Capture button stays horizontally centered with 0, 1, and 30 pages at normal and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );

      for (final textScale in [1.0, 2.0]) {
        for (final pageCount in [0, 1, 30]) {
          final controller = ScannerController(
            storage: storage,
            edgeDetector: _FixedDetector(),
            fileSaver: DeviceFileSaver(platformAdapter: _NoOpPlatform()),
            prefs: prefs,
          );
          await tester.runAsync(() async {
            for (var i = 0; i < pageCount; i++) {
              await controller.addPageFromFile(samplePath);
            }
          });

          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                scannerControllerProvider.overrideWith((ref) => controller),
              ],
              child: MaterialApp(
                theme: AppTheme.light(),
                home: MediaQuery(
                  data: MediaQueryData(
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: const ScannerCameraScreen(
                    debugInitialStatus: ScannerCameraStatus.unavailable,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          final captureRect = tester.getRect(
            find.byKey(const ValueKey('scanner_capture_button')),
          );
          final screenWidth = tester.getSize(find.byType(Scaffold)).width;
          expect(
            captureRect.center.dx,
            closeTo(screenWidth / 2, 1.0),
            reason:
                'Capture button shifted at pageCount=$pageCount, textScale=$textScale',
          );
        }
      }
    },
  );

  testWidgets(
    'ScannerCameraScreen renders permission states in Light, Dark, and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: theme,
              home: const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ScannerCameraScreen(
                  debugInitialStatus: ScannerCameraStatus.permissionDenied,
                ),
              ),
            ),
          ),
        );
        expect(find.text('Camera permission needed'), findsOneWidget);
        expect(find.text('Grant Permission'), findsOneWidget);
      }
    },
  );
}
