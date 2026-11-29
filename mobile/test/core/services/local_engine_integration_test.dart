import 'dart:convert';
import 'dart:io';

import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/core/services/local_converters/local_converters_registry.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test(
    'LocalEngine executes real data, image, and images-to-pdf conversions in isolates',
    () async {
      final engine = LocalEngine(
        handlers: LocalConvertersRegistry.buildHandlers(),
      );

      // 1. JSON -> CSV
      final jsonBytes = utf8.encode('[{"id":1,"city":"Tokyo"}]');
      final dataStates = await engine.convert([
        ConversionInput(
          filename: 'cities.json',
          sizeBytes: jsonBytes.length,
          sourceFormat: 'json',
          targetFormat: 'csv',
          contentType: 'application/json',
          openStream: () => Stream.value(jsonBytes),
        ),
      ]).toList();
      expect(dataStates.last, isA<ConversionDone>());
      final dataDone = dataStates.last as ConversionDone;
      expect(
        await File(dataDone.job.outputPath!).readAsString(),
        contains('Tokyo'),
      );

      // 2. PNG -> JPG
      final sampleImg = img.Image(width: 40, height: 40);
      img.fill(sampleImg, color: img.ColorRgb8(5, 150, 105));
      final pngBytes = img.encodePng(sampleImg);
      final imgStates = await engine.convert([
        ConversionInput(
          filename: 'icon.png',
          sizeBytes: pngBytes.length,
          sourceFormat: 'png',
          targetFormat: 'jpg',
          contentType: 'image/png',
          openStream: () => Stream.value(pngBytes),
        ),
      ]).toList();
      expect(imgStates.last, isA<ConversionDone>());

      // 3. Images -> PDF
      final pdfStates = await engine.convert([
        ConversionInput(
          filename: 'icon.png',
          sizeBytes: pngBytes.length,
          sourceFormat: 'png',
          targetFormat: 'pdf',
          contentType: 'image/png',
          openStream: () => Stream.value(pngBytes),
        ),
      ]).toList();
      expect(pdfStates.last, isA<ConversionDone>());

      engine.dispose();
    },
  );
}
