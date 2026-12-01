import 'dart:io';
import 'dart:typed_data';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_converters/local_converters_registry.dart';
import 'package:convertly_mobile/core/services/local_converters/local_image_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal valid 1x1 lossless WebP (RIFF/WEBP VP8L) for decoder verification.
final Uint8List _valid1x1Webp = Uint8List.fromList([
  0x52,
  0x49,
  0x46,
  0x46,
  0x1a,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
  0x4c,
  0x0d,
  0x00,
  0x00,
  0x00,
  0x2f,
  0x00,
  0x00,
  0x00,
  0x10,
  0x07,
  0x10,
  0x11,
  0x11,
  0x88,
  0x88,
  0xfe,
  0x07,
  0x00,
]);

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('webp_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('LocalConvertersRegistry registers image->webp locally', () {
    final handlers = LocalConvertersRegistry.buildHandlers();
    expect(handlers.containsKey('png->webp'), isTrue);
    expect(handlers.containsKey('jpg->webp'), isTrue);
  });

  test(
    'LocalImageConverter encodes valid WebP and cleans up staged PNG',
    () async {
      final srcImg = img.Image(width: 24, height: 16);
      img.fill(srcImg, color: img.ColorRgb8(16, 185, 129));
      final inPath = '${tempDir.path}/in.png';
      final outPath = '${tempDir.path}/out.webp';
      await File(inPath).writeAsBytes(img.encodePng(srcImg));

      var capturedQuality = -1;
      final res = await LocalImageConverter.convert(
        LocalIsolateRequest(
          inputPaths: [inPath],
          outputPath: outPath,
          sourceFormat: 'png',
          targetFormat: 'webp',
          options: const {'quality': 80},
          maxPages: 1,
        ),
        (_, _, _) {},
        webpEncoder: (sourcePngPath, quality) async {
          capturedQuality = quality;
          final staged = img.decodePng(await File(sourcePngPath).readAsBytes());
          expect(staged, isNotNull);
          expect(staged!.width, 24);
          expect(staged.height, 16);
          return _valid1x1Webp;
        },
      );

      expect(capturedQuality, 80);
      expect(res.outputSizeBytes, _valid1x1Webp.length);
      final outBytes = await File(outPath).readAsBytes();
      final decoded = img.decodeWebP(outBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 1);
      expect(decoded.height, 1);
      // Temp staged PNG must be deleted.
      final leftovers = tempDir.listSync().whereType<File>().where(
        (f) => f.path.contains('webp_stage_'),
      );
      expect(leftovers, isEmpty);
    },
  );

  test(
    'ConversionController falls back to RemoteEngine when local WebP fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const catalog = FormatsCatalog(
        totalPairs: 1,
        pairs: [FormatPair(source: 'png', target: 'webp', converter: 'pillow')],
        bySource: {
          'png': ['webp'],
        },
      );
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(catalog: catalog),
        prefs: prefs,
      );
      await formatsService.refresh();

      final failingLocalEngine = LocalEngine(
        handlers: {
          'png->webp': (_, _) async {
            throw const JobFailedError(
              friendlyMessage: 'Could not encode WebP on this device.',
              nextAction: 'Retrying on the server.',
            );
          },
        },
      );

      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: FakeJobsRepository(),
        prefs: prefs,
        localEngine: failingLocalEngine,
      );

      if (AppConfig.serverToolsEnabled) {
        final doneFuture = controller.stream.firstWhere(
          (s) => s is ConversionDone,
        );
        final pngBytes = img.encodePng(img.Image(width: 8, height: 8));
        await controller.startConversion(
          ConversionInput(
            filename: 'photo.png',
            sizeBytes: pngBytes.length,
            sourceFormat: 'png',
            targetFormat: 'webp',
            contentType: 'image/png',
            openStream: () => Stream.value(pngBytes),
          ),
        );

        final done = await doneFuture as ConversionDone;
        expect(done.job.status.name, 'done');
      } else {
        final failedFuture = controller.stream.firstWhere(
          (s) => s is ConversionFailed,
        );
        final pngBytes = img.encodePng(img.Image(width: 8, height: 8));
        await controller.startConversion(
          ConversionInput(
            filename: 'photo.png',
            sizeBytes: pngBytes.length,
            sourceFormat: 'png',
            targetFormat: 'webp',
            contentType: 'image/png',
            openStream: () => Stream.value(pngBytes),
          ),
        );

        final failed = await failedFuture as ConversionFailed;
        expect(failed.error.friendlyMessage, contains('WebP'));
      }
      controller.dispose();
    },
  );
}
