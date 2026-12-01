import 'dart:io';

import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

class _ThrowingDetector implements EdgeDetector {
  @override
  Future<ScanQuad> detectFromFile(String imagePath) async {
    throw StateError('Simulated detector failure');
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('opencv_edge_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'ScanQuad.orderCorners orders arbitrary 4 corners into TL, TR, BR, BL',
    () {
      final ordered = ScanQuad.orderCorners(const [
        ScanPoint(0.9, 0.85), // BR
        ScanPoint(0.1, 0.15), // TL
        ScanPoint(0.12, 0.88), // BL
        ScanPoint(0.88, 0.12), // TR
      ]);

      expect(ordered.topLeft, const ScanPoint(0.1, 0.15));
      expect(ordered.topRight, const ScanPoint(0.88, 0.12));
      expect(ordered.bottomRight, const ScanPoint(0.9, 0.85));
      expect(ordered.bottomLeft, const ScanPoint(0.12, 0.88));
      expect(ordered.isValidConvex(), isTrue);
    },
  );

  test(
    'OpenCvEdgeDetector detects a page on a plain background and a rotated page',
    () async {
      // Plain dark background with bright white page in center.
      final pageImg = img.Image(width: 400, height: 300);
      img.fill(pageImg, color: img.ColorRgb8(25, 25, 30));
      for (var y = 45; y < 255; y++) {
        for (var x = 60; x < 340; x++) {
          pageImg.setPixelRgb(x, y, 240, 240, 240);
        }
      }
      final pagePath = '${tempDir.path}/page.jpg';
      await File(pagePath).writeAsBytes(img.encodeJpg(pageImg, quality: 95));

      final detector = OpenCvEdgeDetector();
      final quad = await detector.detectFromFile(pagePath);
      expect(quad.isValidConvex(), isTrue);
      expect(quad.area, greaterThan(0.3));

      // Rotated 90 degrees
      final rotated = img.copyRotate(pageImg, angle: 90);
      final rotPath = '${tempDir.path}/rotated.jpg';
      await File(rotPath).writeAsBytes(img.encodeJpg(rotated, quality: 95));
      final rotQuad = await detector.detectFromFile(rotPath);
      expect(rotQuad.isValidConvex(), isTrue);
      expect(rotQuad.area, greaterThan(0.3));
    },
  );

  test(
    'OpenCvEdgeDetector handles blank image and corrupt file via fallback',
    () async {
      final blank = img.Image(width: 200, height: 200);
      img.fill(blank, color: img.ColorRgb8(120, 120, 120));
      final blankPath = '${tempDir.path}/blank.png';
      await File(blankPath).writeAsBytes(img.encodePng(blank));

      final corruptPath = '${tempDir.path}/corrupt.jpg';
      await File(corruptPath).writeAsBytes([1, 2, 3, 4, 5, 6, 7]);

      final detector = OpenCvEdgeDetector();
      final blankQuad = await detector.detectFromFile(blankPath);
      expect(blankQuad, ScanQuad.defaultInset);

      final corruptQuad = await detector.detectFromFile(corruptPath);
      expect(corruptQuad, ScanQuad.defaultInset);
    },
  );

  test(
    'OpenCvEdgeDetector falls back to GradientEdgeDetector on timeout and to defaultInset when all fail',
    () async {
      final pageImg = img.Image(width: 200, height: 150);
      img.fill(pageImg, color: img.ColorRgb8(20, 20, 20));
      for (var y = 25; y < 125; y++) {
        for (var x = 35; x < 165; x++) {
          pageImg.setPixelRgb(x, y, 240, 240, 240);
        }
      }
      final path = '${tempDir.path}/timeout_page.png';
      await File(path).writeAsBytes(img.encodePng(pageImg));

      // Slow OpenCV runner times out -> falls back to GradientEdgeDetector
      final timeoutDetector = OpenCvEdgeDetector(
        timeout: const Duration(milliseconds: 50),
        openCvRunner: (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          return null;
        },
      );
      final fallbackQuad = await timeoutDetector.detectFromFile(path);
      expect(fallbackQuad.isValidConvex(), isTrue);

      // OpenCV throws + fallback throws -> returns ScanQuad.defaultInset
      final allFailDetector = OpenCvEdgeDetector(
        openCvRunner: (_) async => throw StateError('OpenCV failed'),
        fallbackDetector: _ThrowingDetector(),
      );
      expect(await allFailDetector.detectFromFile(path), ScanQuad.defaultInset);
    },
  );
}
