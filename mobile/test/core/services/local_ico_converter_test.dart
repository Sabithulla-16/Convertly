import 'dart:io';
import 'dart:typed_data';

import 'package:convertly_mobile/core/services/local_converters/local_image_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

List<({int width, int height, img.Image image})> _parseIcoEntries(
  Uint8List icoBytes,
) {
  final data = ByteData.sublistView(icoBytes);
  expect(data.getUint16(0, Endian.little), 0); // reserved
  expect(data.getUint16(2, Endian.little), 1); // type = ICO
  final count = data.getUint16(4, Endian.little);

  final entries = <({int width, int height, img.Image image})>[];
  for (var i = 0; i < count; i++) {
    final entryOffset = 6 + i * 16;
    final rawW = icoBytes[entryOffset];
    final rawH = icoBytes[entryOffset + 1];
    final w = rawW == 0 ? 256 : rawW;
    final h = rawH == 0 ? 256 : rawH;
    final sizeBytes = data.getUint32(entryOffset + 8, Endian.little);
    final imgOffset = data.getUint32(entryOffset + 12, Endian.little);
    final payload = icoBytes.sublist(imgOffset, imgOffset + sizeBytes);
    final decoded = img.decodePng(payload);
    expect(decoded, isNotNull, reason: 'Entry ${w}x$h must decode as PNG');
    entries.add((width: w, height: h, image: decoded!));
  }
  return entries;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ico_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<Uint8List> convertTallScreenshot({
    Map<String, dynamic> options = const {},
  }) async {
    // Tall 200x400 screenshot: top half bright red, bottom half bright blue.
    final tall = img.Image(width: 200, height: 400, numChannels: 4);
    for (var y = 0; y < 400; y++) {
      final color = y < 200
          ? img.ColorRgba8(220, 40, 40, 255)
          : img.ColorRgba8(40, 80, 220, 255);
      for (var x = 0; x < 200; x++) {
        tall.setPixel(x, y, color);
      }
    }
    final inPath = '${tempDir.path}/tall.png';
    final outPath = '${tempDir.path}/tall.ico';
    await File(inPath).writeAsBytes(img.encodePng(tall));

    await LocalImageConverter.convert(
      LocalIsolateRequest(
        inputPaths: [inPath],
        outputPath: outPath,
        sourceFormat: 'png',
        targetFormat: 'ico',
        options: options,
        maxPages: 1,
      ),
      (_, _, _) {},
    );
    return File(outPath).readAsBytes();
  }

  test(
    'writes multi-size square ICO [16, 32, 48, 64, 128, 256] with transparent padding by default',
    () async {
      final icoBytes = await convertTallScreenshot();
      final entries = _parseIcoEntries(icoBytes);

      expect(
        entries.map((e) => e.width).toList(),
        [16, 32, 48, 64, 128, 256],
      );
      for (final entry in entries) {
        expect(entry.width, entry.height);
        expect(entry.image.width, entry.width);
        expect(entry.image.height, entry.height);
      }

      // Inspect the 256x256 frame: tall 1:2 image becomes 128x256 centered.
      final frame256 = entries.last.image;
      // Left/right margins (x = 10, x = 245) must be transparent.
      expect(frame256.getPixel(10, 128).a, 0);
      expect(frame256.getPixel(245, 128).a, 0);
      // Top center (x = 128, y = 10) must be opaque red (not cropped!).
      final topCenter = frame256.getPixel(128, 10);
      expect(topCenter.a, 255);
      expect(topCenter.r, greaterThan(180));
      // Bottom center (x = 128, y = 245) must be opaque blue (not cropped!).
      final bottomCenter = frame256.getPixel(128, 245);
      expect(bottomCenter.a, 255);
      expect(bottomCenter.b, greaterThan(180));
    },
  );

  test(
    'crop_square mode produces a centered square filling all edges',
    () async {
      final icoBytes = await convertTallScreenshot(
        options: const {'ico_mode': 'crop_square'},
      );
      final entries = _parseIcoEntries(icoBytes);
      final frame256 = entries.last.image;

      // Corners must be opaque (no transparent sidebars).
      expect(frame256.getPixel(4, 4).a, 255);
      expect(frame256.getPixel(250, 250).a, 255);
    },
  );

  test(
    'fit_color mode pads non-square input with selected background color',
    () async {
      final icoBytes = await convertTallScreenshot(
        options: const {
          'ico_mode': 'fit_color',
          'ico_bg_color': 'emerald',
        },
      );
      final entries = _parseIcoEntries(icoBytes);
      final frame256 = entries.last.image;

      // Left margin should be opaque Emerald (#059669 -> 5, 150, 105).
      final leftMargin = frame256.getPixel(10, 128);
      expect(leftMargin.a, 255);
      expect(leftMargin.r, 5);
      expect(leftMargin.g, 150);
      expect(leftMargin.b, 105);
    },
  );
}
