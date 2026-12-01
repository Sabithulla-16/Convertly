import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scan_image_processor.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_controller.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_crop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _DummyPlatform implements FileSaverPlatform {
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

double _meanLuma(img.Image im) {
  var sum = 0.0;
  for (final p in im) {
    sum += (p.r + p.g + p.b) / 3.0;
  }
  return sum / (im.width * im.height);
}

double _stdDevLuma(img.Image im) {
  final mean = _meanLuma(im);
  var sq = 0.0;
  for (final p in im) {
    final l = (p.r + p.g + p.b) / 3.0;
    sq += (l - mean) * (l - mean);
  }
  return math.sqrt(sq / (im.width * im.height));
}

void main() {
  late Directory cacheRoot;

  setUp(() async {
    cacheRoot = await Directory.systemTemp.createTemp('crop_test_');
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
    'Pixel-level filter tests: Original, Grayscale, B&W, Auto Enhance, Brightness, Contrast',
    () {
      // 20x20 colored gradient image (range 60..190, distinct R/G/B)
      final src = img.Image(width: 20, height: 20);
      for (var y = 0; y < 20; y++) {
        for (var x = 0; x < 20; x++) {
          final v = 60 + ((x + y) * 3);
          src.setPixelRgb(x, y, v, (v * 0.8).round(), (v * 0.6).round());
        }
      }

      // 1. Original: unchanged
      final orig = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(filter: ScanFilter.original),
      );
      expect(img.encodePng(orig), img.encodePng(src));

      // 2. Grayscale: equal RGB channels on every pixel
      final gray = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(filter: ScanFilter.grayscale),
      );
      for (final p in gray) {
        expect(p.r, p.g);
        expect(p.g, p.b);
      }

      // 3. Black & White: only two values (0 or 255)
      final bw = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(filter: ScanFilter.blackAndWhite),
      );
      final uniqueVals = <num>{};
      for (final p in bw) {
        expect(p.r, p.g);
        expect(p.g, p.b);
        uniqueVals.add(p.r);
      }
      expect(uniqueVals, containsAll(<num>[0, 255]));
      expect(uniqueVals.length, 2);

      // 4. Auto Enhance: increases contrast spread vs original
      final enhanced = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(),
      );
      expect(_stdDevLuma(enhanced), greaterThan(_stdDevLuma(src)));

      // 5. Brightness raises mean
      final brighter = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(filter: ScanFilter.original, brightness: 0.5),
      );
      expect(_meanLuma(brighter), greaterThan(_meanLuma(src)));

      // 6. Contrast raises spread
      final contrasted = ScanImageProcessor.applyPageEdit(
        src,
        edit: const PageEdit(filter: ScanFilter.original, contrast: 0.6),
      );
      expect(_stdDevLuma(contrasted), greaterThan(_stdDevLuma(src)));
    },
  );

  test(
    'Apply to All Pages updates every page and regenerates thumbnails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final controller = ScannerController(
        storage: storage,
        edgeDetector: _FixedDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 40, height: 40);
      for (var y = 0; y < 40; y++) {
        for (var x = 0; x < 40; x++) {
          sample.setPixelRgb(x, y, 200, 100, 50);
        }
      }
      final path = '${cacheRoot.path}/color.jpg';
      File(path).writeAsBytesSync(img.encodeJpg(sample));

      await controller.addPageFromFile(path);
      await controller.addPageFromFile(path);

      await controller.applyAppearanceToAllPages(
        const PageEdit(
          filter: ScanFilter.blackAndWhite,
          rotationQuarterTurns: 1,
        ),
      );

      final active = controller.state as ScannerSessionActive;
      for (final page in active.session.pages) {
        expect(page.edit.filter, ScanFilter.blackAndWhite);
        expect(page.edit.rotationQuarterTurns, 1);
        final thumb = img.decodeJpg(File(page.thumbPath).readAsBytesSync())!;
        // Center pixel of regenerated B&W thumbnail must be grayscale (R == G == B).
        final center = thumb.getPixel(thumb.width ~/ 2, thumb.height ~/ 2);
        expect((center.r - center.b).abs(), lessThanOrEqualTo(4));
      }
      controller.dispose();
    },
  );

  testWidgets(
    'ScannerCropScreen renders controls and queue progress in Light, Dark, and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(210, 210, 210));
      final path = '${cacheRoot.path}/page.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final controller = ScannerController(
          storage: storage,
          edgeDetector: _FixedDetector(),
          fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
          prefs: prefs,
        );
        final page = await tester.runAsync(
          () => controller.addPageFromFile(path),
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              scannerControllerProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ScannerCropScreen(
                  pageId: page!.id,
                  isNew: true,
                  queueIndex: 2,
                  queueTotal: 5,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Crop & Edit'), findsOneWidget);
        expect(find.text('Photo 2 of 5'), findsOneWidget);
        expect(find.text('Auto Crop'), findsOneWidget);
        expect(find.text('Full Image'), findsOneWidget);
        expect(find.text('Apply to All Pages'), findsOneWidget);
        expect(find.text('Save Changes'), findsOneWidget);
      }
    },
  );

  test(
    'brightnessContrastMatrix matches applyBrightnessContrast pixel pipeline',
    () {
      final src = img.Image(width: 4, height: 1)
        ..setPixelRgb(0, 0, 10, 40, 90)
        ..setPixelRgb(1, 0, 128, 128, 128)
        ..setPixelRgb(2, 0, 200, 150, 50)
        ..setPixelRgb(3, 0, 250, 240, 230);

      for (final (b, c) in [
        (-0.6, 0.3),
        (0.5, -0.4),
        (0.35, 0.7),
        (0.0, 0.0),
      ]) {
        final m = ScanImageProcessor.brightnessContrastMatrix(
          brightness: b,
          contrast: c,
        );
        final out = ScanImageProcessor.applyBrightnessContrast(
          src,
          brightness: b,
          contrast: c,
        );
        for (var x = 0; x < 4; x++) {
          final sp = src.getPixel(x, 0);
          final op = out.getPixel(x, 0);
          final mr = (m[0] * sp.r + m[4]).round().clamp(0, 255);
          final mg = (m[6] * sp.g + m[9]).round().clamp(0, 255);
          final mb = (m[12] * sp.b + m[14]).round().clamp(0, 255);
          expect((op.r - mr).abs(), lessThanOrEqualTo(1));
          expect((op.g - mg).abs(), lessThanOrEqualTo(1));
          expect((op.b - mb).abs(), lessThanOrEqualTo(1));
        }
      }
    },
  );

  testWidgets(
    'Brightness slider updates ColorFilter immediately on drag, resets matrix after quality render, and coalesces renders',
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
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 40, height: 60);
      img.fill(sample, color: img.ColorRgb8(180, 180, 180));
      final path = '${cacheRoot.path}/slider.jpg';
      final encodedSample = Uint8List.fromList(img.encodeJpg(sample));
      await tester.runAsync(() async {
        await File(path).writeAsBytes(encodedSample);
      });
      final page = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;

      final recordedEdits = <PageEdit>[];
      final firstRenderGate = Completer<void>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ScannerCropScreen(
              pageId: page.id,
              previewRenderer: ({required proxyPath, required edit}) async {
                recordedEdits.add(edit);
                if (recordedEdits.length == 1 && !firstRenderGate.isCompleted) {
                  await firstRenderGate.future;
                }
                return encodedSample;
              },
            ),
          ),
        ),
      );
      await tester.pump();

      // Release initial Auto Enhance render.
      firstRenderGate.complete();
      await tester.pump();
      recordedEdits.clear();

      // Drag Brightness slider: onChanged updates ColorFilter matrix immediately
      // BEFORE the 150ms quality render fires.
      final sliderFinder = find.byKey(const ValueKey('slider_Brightness'));
      final sliderWidget = tester.widget<Slider>(sliderFinder);
      sliderWidget.onChanged!(0.5);
      await tester.pump();

      expect(find.text('+50%'), findsOneWidget);
      expect(recordedEdits, isEmpty);
      final filteredDuringDrag = tester.widget<ColorFiltered>(
        find.byKey(const ValueKey('crop_preview_color_filtered')),
      );
      expect(
        filteredDuringDrag.colorFilter,
        ColorFilter.matrix(
          ScanImageProcessor.brightnessContrastMatrix(
            brightness: 0.5,
            contrast: 0,
          ),
        ),
      );

      // Trigger quality layer via onChangeEnd -> quality render completes and
      // resets ColorFiltered matrix to identity (no double application).
      sliderWidget.onChangeEnd!(0.5);
      await tester.pump();
      await tester.pump();
      expect(recordedEdits.length, 1);
      expect(recordedEdits.last.brightness, closeTo(0.5, 0.001));

      final filteredAfterBake = tester.widget<ColorFiltered>(
        find.byKey(const ValueKey('crop_preview_color_filtered')),
      );
      expect(
        filteredAfterBake.colorFilter,
        ColorFilter.matrix(
          ScanImageProcessor.brightnessContrastMatrix(
            brightness: 0,
            contrast: 0,
          ),
        ),
      );

      // Coalescing test: rapid filter taps while a render is in flight only
      // render the latest filter, skipping intermediate ones.
      recordedEdits.clear();
      final controller2 = ScannerController(
        storage: storage,
        edgeDetector: _FixedDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );
      final page2 = await tester.runAsync(
        () => controller2.addPageFromFile(path),
      );
      final gate2 = Completer<void>();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller2),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: ScannerCropScreen(
                pageId: page2!.id,
                previewRenderer: ({required proxyPath, required edit}) async {
                  recordedEdits.add(edit);
                  if (recordedEdits.length == 1) {
                    await gate2.future;
                  }
                  return encodedSample;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // Initial render is now in flight on gate2. Tap Magic Color then Remove Shadows.
      await tester.tap(find.text('Magic Color'));
      await tester.pump();
      await tester.tap(find.text('Remove Shadows'));
      await tester.pump();

      gate2.complete();
      await tester.pump();
      await tester.pump();

      // Should have rendered initial (Auto Enhance) and latest (Remove Shadows),
      // skipping intermediate Magic Color.
      expect(
        recordedEdits.map((e) => e.filter).toList(),
        [ScanFilter.autoEnhance, ScanFilter.removeShadows],
      );
    },
  );

  test(
    'Pixel-level tests for Magic Color, Remove Shadows, Sharpen, Whiteboard, Receipt, and Warm',
    () {
      // 1. Remove Shadows & Whiteboard on uneven shaded background (left dark 70, right bright 220)
      final shaded = img.Image(width: 40, height: 40);
      for (var y = 0; y < 40; y++) {
        for (var x = 0; x < 40; x++) {
          final bg = 70 + ((x * 150) ~/ 39);
          shaded.setPixelRgb(x, y, bg, bg, bg);
        }
      }
      final shadowRemoved = ScanImageProcessor.applyPageEdit(
        shaded,
        edit: const PageEdit(filter: ScanFilter.removeShadows),
      );
      expect(_stdDevLuma(shadowRemoved), lessThan(_stdDevLuma(shaded) * 0.5));

      final whiteboard = ScanImageProcessor.applyPageEdit(
        shaded,
        edit: const PageEdit(filter: ScanFilter.whiteboard),
      );
      expect(_meanLuma(whiteboard), greaterThan(220));

      // 2. Receipt: uneven background with a dark thin line -> strictly {0, 255}, line stays 0
      final receiptSrc = shaded.clone();
      for (var x = 10; x < 30; x++) {
        receiptSrc.setPixelRgb(x, 20, 20, 20, 20);
      }
      final receiptOut = ScanImageProcessor.applyPageEdit(
        receiptSrc,
        edit: const PageEdit(filter: ScanFilter.receipt),
      );
      final receiptVals = <num>{};
      for (final p in receiptOut) {
        expect(p.r, p.g);
        expect(p.g, p.b);
        receiptVals.add(p.r);
      }
      expect(receiptVals, containsAll(<num>[0, 255]));
      expect(receiptVals.length, 2);
      expect(receiptOut.getPixel(20, 20).r, 0);

      // 3. Sharpen: increases edge contrast across a soft step
      final softEdge = img.Image(width: 12, height: 12);
      for (var y = 0; y < 12; y++) {
        for (var x = 0; x < 12; x++) {
          final v = x < 5 ? 80 : (x == 5 ? 120 : 200);
          softEdge.setPixelRgb(x, y, v, v, v);
        }
      }
      final sharpened = ScanImageProcessor.applyPageEdit(
        softEdge,
        edit: const PageEdit(filter: ScanFilter.sharpen),
      );
      final origDiff = (softEdge.getPixel(6, 6).r - softEdge.getPixel(5, 6).r)
          .abs();
      final sharpDiff =
          (sharpened.getPixel(6, 6).r - sharpened.getPixel(5, 6).r).abs();
      expect(sharpDiff, greaterThan(origDiff));

      // 4. Warm: raises red-to-blue ratio
      final neutral = img.Image(width: 10, height: 10);
      img.fill(neutral, color: img.ColorRgb8(150, 150, 150));
      final warmed = ScanImageProcessor.applyPageEdit(
        neutral,
        edit: const PageEdit(filter: ScanFilter.warm),
      );
      final wp = warmed.getPixel(5, 5);
      expect(wp.r / wp.b, greaterThan(1.15));

      // 5. Magic Color: whitens near-neutral bright paper and boosts vivid ink
      final doc = img.Image(width: 10, height: 10);
      img.fill(doc, color: img.ColorRgb8(205, 205, 205));
      doc.setPixelRgb(5, 5, 40, 120, 220);
      final magic = ScanImageProcessor.applyPageEdit(
        doc,
        edit: const PageEdit(filter: ScanFilter.magicColor),
      );
      expect(magic.getPixel(0, 0).r, greaterThan(220));
      expect(magic.getPixel(5, 5).b, greaterThan(magic.getPixel(5, 5).r));
    },
  );

  testWidgets(
    'Filter selection persists to PageEdit and rotation invalidates filter thumbnails',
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
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 40, height: 60);
      img.fill(sample, color: img.ColorRgb8(150, 150, 150));
      final path = '${cacheRoot.path}/warm_persist.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });
      final page = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;

      final router = GoRouter(
        initialLocation: '/crop',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('REVIEW_ROUTE')),
            routes: [
              GoRoute(
                path: 'crop',
                builder: (_, _) => ScannerCropScreen(pageId: page.id),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      // Scroll filter list to Warm, tap it, rotate right, and save.
      final warmFilter = find.ancestor(
        of: find.text('Warm'),
        matching: find.byType(InkWell),
      );
      await tester.scrollUntilVisible(
        find.text('Warm'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(warmFilter);
      await tester.tap(warmFilter);
      await tester.pump();
      await tester.tap(find.byTooltip('Rotate Right'));
      await tester.pump();

      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await tester.pump();
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        final current = (controller.state as ScannerSessionActive).session
            .pageById(page.id)!;
        if (current.edit.filter == ScanFilter.warm &&
            current.edit.rotationQuarterTurns == 1) {
          break;
        }
      }

      final updated = (controller.state as ScannerSessionActive).session
          .pageById(
            page.id,
          )!;
      expect(updated.edit.filter, ScanFilter.warm);
      expect(updated.edit.rotationQuarterTurns, 1);
    },
  );

  test(
    'computeCropLoupeLayout keeps loupe inside bounds, flips near top, and centers on corner',
    () {
      const bounds = Size(300, 400);
      const loupeSize = 108.0;
      const half = loupeSize / 2;

      for (final corner in [
        Offset.zero,
        const Offset(300, 0),
        const Offset(300, 400),
        const Offset(0, 400),
        const Offset(150, 200),
      ]) {
        final layout = computeCropLoupeLayout(
          cornerPos: corner,
          bounds: bounds,
        );
        expect(
          layout.loupeTopLeft.dx,
          inInclusiveRange(0, bounds.width - loupeSize),
        );
        expect(
          layout.loupeTopLeft.dy,
          inInclusiveRange(0, bounds.height - loupeSize),
        );

        // Magnification center equals corner point.
        final loupeCenter = layout.loupeTopLeft + const Offset(half, half);
        final magCenter = loupeCenter + layout.focalPointOffset;
        expect((magCenter.dx - corner.dx).abs(), lessThan(0.001));
        expect((magCenter.dy - corner.dy).abs(), lessThan(0.001));
      }

      // Near top edge: flips below the finger.
      final topLayout = computeCropLoupeLayout(
        cornerPos: const Offset(100, 10),
        bounds: bounds,
      );
      expect(topLayout.loupeTopLeft.dy, greaterThan(10));

      // Near bottom edge: placed above the finger.
      final bottomLayout = computeCropLoupeLayout(
        cornerPos: const Offset(100, 380),
        bounds: bounds,
      );
      expect(bottomLayout.loupeTopLeft.dy + loupeSize, lessThan(380));
    },
  );

  testWidgets(
    'Crop corner loupe appears on drag start and disappears on release in Light, Dark, and 200% text',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );

      final sample = img.Image(width: 60, height: 80);
      img.fill(sample, color: img.ColorRgb8(200, 200, 200));
      final path = '${cacheRoot.path}/loupe.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final controller = ScannerController(
          storage: storage,
          edgeDetector: _FixedDetector(),
          fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
          prefs: prefs,
        );
        final page = await tester.runAsync(
          () => controller.addPageFromFile(path),
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              scannerControllerProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ScannerCropScreen(pageId: page!.id),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('crop_corner_loupe')), findsNothing);

        final handleFinder = find.bySemanticsLabel('Crop corner 1');
        final gesture = await tester.startGesture(
          tester.getCenter(handleFinder),
        );
        await gesture.moveBy(const Offset(12, 12));
        await tester.pump();

        expect(find.byKey(const ValueKey('crop_corner_loupe')), findsOneWidget);

        await gesture.up();
        await tester.pump();

        expect(find.byKey(const ValueKey('crop_corner_loupe')), findsNothing);
      }
    },
  );

  testWidgets(
    'Dragging crop corner 100 moves does not rebuild toolbar, filter row, or sliders',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final controller = ScannerController(
        storage: storage,
        edgeDetector: _FixedDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 40, height: 60);
      img.fill(sample, color: img.ColorRgb8(150, 150, 150));
      final path = '${cacheRoot.path}/drag_perf.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });
      final page = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;

      final buildCounts = <String, int>{
        'toolbar': 0,
        'filter_row': 0,
        'sliders': 0,
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ScannerCropScreen(
              pageId: page.id,
              loupeImageLoader: (_) async => null,
              onSectionBuild: (section) {
                buildCounts[section] = (buildCounts[section] ?? 0) + 1;
              },
            ),
          ),
        ),
      );
      await tester.pump();

      final initialToolbar = buildCounts['toolbar']!;
      final initialFilters = buildCounts['filter_row']!;
      final initialSliders = buildCounts['sliders']!;

      final handleFinder = find.bySemanticsLabel('Crop corner 1');
      final startCenter = tester.getCenter(handleFinder);
      final gesture = await tester.startGesture(startCenter);
      await tester.pump();

      for (var i = 0; i < 100; i++) {
        await gesture.moveBy(const Offset(0.3, 0.3));
        await tester.pump();
      }

      expect(find.byKey(const ValueKey('crop_corner_loupe')), findsOneWidget);
      expect(buildCounts['toolbar'], initialToolbar);
      expect(buildCounts['filter_row'], initialFilters);
      expect(buildCounts['sliders'], initialSliders);
      expect(tester.getCenter(handleFinder).dx, greaterThan(startCenter.dx));

      await gesture.up();
      await tester.pump();
      expect(find.byKey(const ValueKey('crop_corner_loupe')), findsNothing);
    },
  );

  testWidgets(
    'Magnifier image is decoded once per drag and never during moves',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = ScanSessionStorage(
        cacheDirProvider: () async => cacheRoot,
      );
      final controller = ScannerController(
        storage: storage,
        edgeDetector: _FixedDetector(),
        fileSaver: DeviceFileSaver(platformAdapter: _DummyPlatform()),
        prefs: prefs,
      );

      final sample = img.Image(width: 40, height: 60);
      img.fill(sample, color: img.ColorRgb8(180, 180, 180));
      final path = '${cacheRoot.path}/loupe_decode.jpg';
      await tester.runAsync(() async {
        await File(path).writeAsBytes(img.encodeJpg(sample));
      });
      final page = (await tester.runAsync(
        () => controller.addPageFromFile(path),
      ))!;

      var decodeCount = 0;
      Future<ui.Image?> fakeLoader(String _) async {
        decodeCount++;
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          const Rect.fromLTWH(0, 0, 10, 10),
          Paint()..color = const Color(0xFFCCCCCC),
        );
        return recorder.endRecording().toImage(10, 10);
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            scannerControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ScannerCropScreen(
              pageId: page.id,
              loupeImageLoader: fakeLoader,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(decodeCount, 0);

      final handleFinder = find.bySemanticsLabel('Crop corner 1');
      final gesture = await tester.startGesture(
        tester.getCenter(handleFinder),
      );
      await tester.pump();
      expect(decodeCount, 1);

      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(0.5, 0.5));
        await tester.pump();
      }
      expect(decodeCount, 1);

      await gesture.up();
      await tester.pump();
      expect(decodeCount, 1);
    },
  );

  test(
    'CropOverlayPainter and CropLoupePainter shouldRepaint returns false when unchanged',
    () {
      final dragNotifier = ValueNotifier(
        const CropDragState(quad: ScanQuad.defaultInset),
      );
      final imageNotifier = ValueNotifier<ui.Image?>(null);
      addTearDown(() {
        dragNotifier.dispose();
        imageNotifier.dispose();
      });

      final o1 = CropOverlayPainter(
        dragNotifier: dragNotifier,
        lineColor: const Color(0xFF10B981),
        scrimColor: const Color(0x99000000),
        handleFillColor: const Color(0xFFFFFFFF),
      );
      final o2 = CropOverlayPainter(
        dragNotifier: dragNotifier,
        lineColor: const Color(0xFF10B981),
        scrimColor: const Color(0x99000000),
        handleFillColor: const Color(0xFFFFFFFF),
      );
      final oChanged = CropOverlayPainter(
        dragNotifier: dragNotifier,
        lineColor: const Color(0xFF059669),
        scrimColor: const Color(0x99000000),
        handleFillColor: const Color(0xFFFFFFFF),
      );
      expect(o2.shouldRepaint(o1), isFalse);
      expect(oChanged.shouldRepaint(o1), isTrue);

      final l1 = CropLoupePainter(
        dragNotifier: dragNotifier,
        imageNotifier: imageNotifier,
        previewSize: const Size(300, 400),
        rotationQuarterTurns: 0,
        lineColor: const Color(0xFF10B981),
        backgroundColor: const Color(0xFFFFFFFF),
        darkStrokeColor: const Color(0xFF000000),
        lightStrokeColor: const Color(0xFFFFFFFF),
      );
      final l2 = CropLoupePainter(
        dragNotifier: dragNotifier,
        imageNotifier: imageNotifier,
        previewSize: const Size(300, 400),
        rotationQuarterTurns: 0,
        lineColor: const Color(0xFF10B981),
        backgroundColor: const Color(0xFFFFFFFF),
        darkStrokeColor: const Color(0xFF000000),
        lightStrokeColor: const Color(0xFFFFFFFF),
      );
      final lChanged = CropLoupePainter(
        dragNotifier: dragNotifier,
        imageNotifier: imageNotifier,
        previewSize: const Size(300, 400),
        rotationQuarterTurns: 1,
        lineColor: const Color(0xFF10B981),
        backgroundColor: const Color(0xFFFFFFFF),
        darkStrokeColor: const Color(0xFF000000),
        lightStrokeColor: const Color(0xFFFFFFFF),
      );
      expect(l2.shouldRepaint(l1), isFalse);
      expect(lChanged.shouldRepaint(l1), isTrue);
    },
  );

  test(
    'CropLoupePainter leaves center gap clear and paints dual dark/light reticle ticks',
    () async {
      final dragNotifier = ValueNotifier(
        const CropDragState(
          quad: ScanQuad.defaultInset,
          activeHandleIndex: 0,
        ),
      );
      final imageNotifier = ValueNotifier<ui.Image?>(null);
      addTearDown(() {
        dragNotifier.dispose();
        imageNotifier.dispose();
      });

      const bgColor = Color(0xFF808080);
      const darkColor = Color(0xFF000000);
      const lightColor = Color(0xFFFFFFFF);
      final painter = CropLoupePainter(
        dragNotifier: dragNotifier,
        imageNotifier: imageNotifier,
        previewSize: const Size(300, 400),
        rotationQuarterTurns: 0,
        lineColor: const Color(0xFF10B981),
        backgroundColor: bgColor,
        darkStrokeColor: darkColor,
        lightStrokeColor: lightColor,
      );

      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(108, 108));
      final rendered = await recorder.endRecording().toImage(108, 108);
      final byteData = (await rendered.toByteData())!;
      rendered.dispose();

      int pixelAt(int x, int y) {
        final idx = (y * 108 + x) * 4;
        return (byteData.getUint8(idx + 3) << 24) |
            (byteData.getUint8(idx) << 16) |
            (byteData.getUint8(idx + 1) << 8) |
            byteData.getUint8(idx + 2);
      }

      // 1. Center gap (radius <= 9 around (54, 54)) must remain pure background.
      for (var dy = -9; dy <= 9; dy++) {
        for (var dx = -9; dx <= 9; dx++) {
          if (dx * dx + dy * dy <= 81) {
            expect(pixelAt(54 + dx, 54 + dy), bgColor.toARGB32());
          }
        }
      }

      // 2. Reticle ticks (at 12..20 dp from center) must have light center & dark under-stroke.
      int redAt(int x, int y) => byteData.getUint8((y * 108 + x) * 4);
      expect(redAt(54 - 16, 54), greaterThan(135));
      expect(redAt(54 + 16, 54), greaterThan(135));
      expect(redAt(54, 54 - 16), greaterThan(135));
      expect(redAt(54, 54 + 16), greaterThan(135));

      expect(redAt(54 - 16, 52), lessThan(120));
    },
  );

  test(
    'CropOverlayPainter switches active handle to hollow ring during drag and restores fill on release',
    () async {
      final dragNotifier = ValueNotifier(
        const CropDragState(
          quad: ScanQuad(
            topLeft: ScanPoint(0.2, 0.2),
            topRight: ScanPoint(0.8, 0.2),
            bottomRight: ScanPoint(0.8, 0.8),
            bottomLeft: ScanPoint(0.2, 0.8),
          ),
        ),
      );
      addTearDown(dragNotifier.dispose);

      const fillColor = Color(0xFFFFFFFF);
      final painter = CropOverlayPainter(
        dragNotifier: dragNotifier,
        lineColor: const Color(0xFF10B981),
        scrimColor: const Color(0x00000000),
        handleFillColor: fillColor,
      );

      Future<int> renderCornerCenterAlpha() async {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(100, 100));
        final image = await recorder.endRecording().toImage(100, 100);
        final data = (await image.toByteData())!;
        image.dispose();
        // Sample inside the handle interior (24, 24), away from the quad edge at (20, 20).
        const idx = (24 * 100 + 24) * 4;
        return data.getUint8(idx + 3);
      }

      // Idle: handle center is filled (opaque).
      expect(await renderCornerCenterAlpha(), 255);

      // Dragging handle 0: hollow ring (center transparent).
      dragNotifier.value = CropDragState(
        quad: dragNotifier.value.quad,
        activeHandleIndex: 0,
      );
      expect(await renderCornerCenterAlpha(), 0);

      // Released: restored to filled handle.
      dragNotifier.value = CropDragState(quad: dragNotifier.value.quad);
      expect(await renderCornerCenterAlpha(), 255);
    },
  );
}
