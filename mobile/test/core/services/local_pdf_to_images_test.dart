import 'dart:io';

import 'package:archive/archive.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_export_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pdf_images_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<img.Image?> fakeRender(int pageNumber, int dpi) async {
    final im = img.Image(width: 20, height: 20);
    img.fill(im, color: img.ColorRgb8(pageNumber * 20, 100, 150));
    return im;
  }

  LocalIsolateRequest makeRequest({
    required String targetFormat,
    Map<String, dynamic> options = const {},
    int maxPages = 50,
  }) {
    return LocalIsolateRequest(
      inputPaths: ['${tempDir.path}/dummy.pdf'],
      outputPath: '${tempDir.path}/out_converted.zip',
      sourceFormat: 'pdf',
      targetFormat: targetFormat,
      options: options,
      maxPages: maxPages,
      action: 'images',
    );
  }

  test('single page outputs a single image file (not ZIP)', () async {
    final res = await LocalPdfExportConverter.pdfToImagesFromPageCount(
      totalPages: 5,
      request: makeRequest(
        targetFormat: 'png',
        options: const {'page_mode': 'range', 'pages': '3'},
      ),
      onProgress: (_, _, _) {},
      renderPage: fakeRender,
    );

    expect(res.outputPath.endsWith('.png'), isTrue);
    final decoded = img.decodePng(await File(res.outputPath).readAsBytes());
    expect(decoded, isNotNull);
    expect(decoded!.width, 20);
  });

  test('page range "1-3, 5" outputs a ZIP with 4 matching images', () async {
    final res = await LocalPdfExportConverter.pdfToImagesFromPageCount(
      totalPages: 6,
      request: makeRequest(
        targetFormat: 'jpg',
        options: const {'page_mode': 'range', 'pages': '1-3, 5', 'quality': 85},
      ),
      onProgress: (_, _, _) {},
      renderPage: fakeRender,
    );

    expect(res.outputPath.endsWith('.zip'), isTrue);
    final archive = ZipDecoder().decodeBytes(
      await File(res.outputPath).readAsBytes(),
    );
    expect(
      archive.files.map((f) => f.name).toList(),
      ['page_001.jpg', 'page_002.jpg', 'page_003.jpg', 'page_005.jpg'],
    );
  });

  test('all pages outputs a ZIP with all pages', () async {
    final res = await LocalPdfExportConverter.pdfToImagesFromPageCount(
      totalPages: 3,
      request: makeRequest(targetFormat: 'png'),
      onProgress: (_, _, _) {},
      renderPage: fakeRender,
    );

    final archive = ZipDecoder().decodeBytes(
      await File(res.outputPath).readAsBytes(),
    );
    expect(archive.files.length, 3);
  });

  test('invalid range throws ValidationError', () async {
    await expectLater(
      () => LocalPdfExportConverter.pdfToImagesFromPageCount(
        totalPages: 4,
        request: makeRequest(
          targetFormat: 'jpg',
          options: const {'page_mode': 'range', 'pages': '2-9'},
        ),
        onProgress: (_, _, _) {},
        renderPage: fakeRender,
      ),
      throwsA(isA<ValidationError>()),
    );
  });

  test('over 50-page cap throws ValidationError', () async {
    await expectLater(
      () => LocalPdfExportConverter.pdfToImagesFromPageCount(
        totalPages: 60,
        request: makeRequest(targetFormat: 'jpg'),
        onProgress: (_, _, _) {},
        renderPage: fakeRender,
      ),
      throwsA(isA<ValidationError>()),
    );
  });

  testWidgets(
    'ConversionSetupScreen renders PDF-to-JPG options in Light & Dark',
    (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const catalog = FormatsCatalog(
        pairs: [
          FormatPair(
            source: 'pdf',
            target: 'jpg',
            converter: 'local',
            maxSizeMb: 50,
          ),
        ],
        bySource: {
          'pdf': ['jpg'],
        },
        totalPairs: 1,
      );
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(catalog: catalog),
        prefs: prefs,
      );
      await formatsService.refresh();

      final pdfFile = PickedFileInfo(
        filename: 'slides.pdf',
        sizeBytes: 2048,
        declaredExtension: 'pdf',
        headerBytes: const [0x25, 0x50, 0x44, 0x46],
        contentType: 'application/pdf',
        openStream: () => const Stream.empty(),
      );

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
              formatsCatalogProvider.overrideWith(
                (ref) => FormatsCatalogNotifier(formatsService),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              home: ConversionSetupScreen(
                initialFile: pdfFile,
                preselectedSource: 'pdf',
                preselectedTarget: 'jpg',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Options'));
        await tester.pumpAndSettle();

        expect(find.text('All pages'), findsOneWidget);
        expect(find.text('Page range'), findsOneWidget);
        expect(find.text('150 DPI'), findsOneWidget);
        expect(find.text('JPG quality'), findsOneWidget);
      }
    },
  );
}
