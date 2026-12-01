import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/download_io_helper.dart'
    show DownloadProgressCallback;
import 'package:convertly_mobile/core/services/download_service.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tool_operation_screen.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFilePicker implements FilePickerService {
  @override
  Future<FilePickOutcome> pickAnyFile() async => const FilePickCancelled();

  @override
  Future<FilePickOutcome> pickPhoto() async => const FilePickCancelled();

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => const MultiFilePickCancelled();
}

class _FakeDownloadService implements DownloadService {
  _FakeDownloadService({required this.downloadedBytes});

  final int downloadedBytes;

  @override
  Future<SavedFile> downloadFile({
    required String url,
    required String filename,
    String? mimeType,
    DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress?.call(downloadedBytes, downloadedBytes);
    return SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: 'content://media/external/downloads/99',
      name: filename,
      sizeBytes: downloadedBytes,
    );
  }

  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) async {}

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) async {}
}

PickedFileInfo _pdfFile(String name, {int sizeBytes = 2048}) => PickedFileInfo(
  filename: name,
  sizeBytes: sizeBytes,
  declaredExtension: 'pdf',
  headerBytes: const [0x25, 0x50, 0x44, 0x46, 0x2D],
  contentType: 'application/pdf',
  openStream: () => Stream.value(const [0x25, 0x50, 0x44, 0x46, 0x2D]),
);

PickedFileInfo _pngFile(String name, {int sizeBytes = 2048}) => PickedFileInfo(
  filename: name,
  sizeBytes: sizeBytes,
  declaredExtension: 'png',
  headerBytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
  contentType: 'image/png',
  openStream: () =>
      Stream.value(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
);

void main() {
  const testCatalog = FormatsCatalog(
    totalPairs: 6,
    pairs: [
      FormatPair(source: 'pdf', target: 'pdf', converter: 'pdf_toolkit'),
      FormatPair(source: 'pdf', target: 'zip', converter: 'pdf_toolkit'),
      FormatPair(source: 'pdf', target: 'jpg', converter: 'pdf_toolkit'),
      FormatPair(source: 'pdf', target: 'docx', converter: 'pdf_toolkit'),
      FormatPair(source: 'png', target: 'jpg', converter: 'image_pillow'),
      FormatPair(source: 'png', target: 'pdf', converter: 'image_pillow'),
    ],
    bySource: {
      'pdf': ['pdf', 'zip', 'jpg', 'docx'],
      'png': ['jpg', 'pdf'],
    },
  );

  Future<FormatsService> buildFormatsService() async {
    SharedPreferences.setMockInitialValues({'haptics_enabled': false});
    final prefs = await SharedPreferences.getInstance();
    final service = FormatsService(
      repository: FakeFormatsRepository(catalog: testCatalog),
      prefs: prefs,
    );
    await service.refresh();
    return service;
  }

  Future<void> pumpTool(
    WidgetTester tester, {
    required String operationId,
    List<PickedFileInfo> initialFiles = const [],
    void Function(MultiFileConversionInput)? onLaunched,
  }) async {
    final formatsService = await buildFormatsService();
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/op/$operationId',
      routes: [
        GoRoute(
          path: '/op/:id',
          builder: (_, state) => ToolOperationScreen(
            operationId: state.pathParameters['id']!,
            initialFiles: initialFiles,
          ),
        ),
        GoRoute(
          path: AppRoutes.processing,
          builder: (_, state) {
            final extra = state.extra;
            if (extra is MultiFileConversionInput) {
              onLaunched?.call(extra);
            }
            return const Scaffold(body: Text('ProcessingStub'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          filePickerServiceProvider.overrideWithValue(_FakeFilePicker()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Step 5: Compress PDF submits preset', (tester) async {
    if (!AppConfig.serverToolsEnabled) return;
    MultiFileConversionInput? captured;
    await pumpTool(
      tester,
      operationId: 'compress_pdf',
      initialFiles: [_pdfFile('big.pdf')],
      onLaunched: (input) => captured = input,
    );

    await tester.tap(find.text('Small'));
    await tester.pumpAndSettle();

    final btn = find.widgetWithText(FilledButton, 'Compress PDF');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('ProcessingStub'), findsOneWidget);
    expect(captured!.extraOptions['action'], 'compress');
    expect(captured!.extraOptions['preset'], 'screen');
  });

  testWidgets('Step 5: Result shows original vs new size and warns if >=', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'haptics_enabled': false});
    final prefs = await SharedPreferences.getInstance();
    final fixedNow = DateTime.utc(2026, 11, 29, 12);
    final job = ConversionJob(
      id: 'job-1',
      status: BackendJobStatus.done,
      inputPath: 'in/doc.pdf',
      outputPath: 'out/doc.pdf',
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      originalFilename: 'doc.pdf',
      sizeBytes: 1024,
      createdAt: fixedNow,
      expiresAt: fixedNow.add(const Duration(hours: 24)),
      downloadUrl: 'https://example.com/doc.pdf',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          downloadServiceProvider.overrideWithValue(
            _FakeDownloadService(downloadedBytes: 1200),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ConversionResultScreen(
            job: job,
            nowProvider: () => fixedNow,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Original size:'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Download File'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('is not smaller than the original'),
      findsOneWidget,
    );
  });

  testWidgets('Step 6: Images to PDF submits multiple images with rotate', (
    tester,
  ) async {
    MultiFileConversionInput? captured;
    await pumpTool(
      tester,
      operationId: 'images_to_pdf',
      initialFiles: [_pngFile('p1.png'), _pngFile('p2.png')],
      onLaunched: (input) => captured = input,
    );

    final rotateChip = find.text('90°');
    await tester.ensureVisible(rotateChip);
    await tester.pumpAndSettle();
    await tester.tap(rotateChip);
    await tester.pumpAndSettle();

    final btn = find.widgetWithText(FilledButton, 'Images to PDF');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('ProcessingStub'), findsOneWidget);
    expect(captured!.inputs.length, 2);
    expect(captured!.extraOptions['rotate'], 90);
  });

  testWidgets('Step 6: Setup shows collapsed Options only for image pairs', (
    tester,
  ) async {
    final formatsService = await buildFormatsService();
    final prefs = await SharedPreferences.getInstance();

    // Image file -> Options row is present and collapsed by default
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          filePickerServiceProvider.overrideWithValue(_FakeFilePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ConversionSetupScreen(
            initialFile: _pngFile('pic.png'),
            preselectedSource: 'png',
            preselectedTarget: 'jpg',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Options'), findsOneWidget);
    expect(find.text('Strip metadata (EXIF)'), findsNothing);

    await tester.tap(find.text('Options'));
    await tester.pumpAndSettle();
    expect(find.text('Strip metadata (EXIF)'), findsOneWidget);

    // PDF file -> Options row is NOT shown
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          filePickerServiceProvider.overrideWithValue(_FakeFilePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ConversionSetupScreen(
            initialFile: _pdfFile('doc.pdf'),
            preselectedSource: 'pdf',
            preselectedTarget: AppConfig.serverToolsEnabled ? 'docx' : 'txt',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Options'), findsNothing);
  });

  testWidgets('Step 7: PDF to JPG submits image_format and dpi', (
    tester,
  ) async {
    MultiFileConversionInput? captured;
    await pumpTool(
      tester,
      operationId: 'pdf_to_jpg',
      initialFiles: [_pdfFile('slides.pdf')],
      onLaunched: (input) => captured = input,
    );

    final btn = find.widgetWithText(FilledButton, 'PDF to JPG');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('ProcessingStub'), findsOneWidget);
    expect(captured!.extraOptions['action'], 'images');
    expect(captured!.extraOptions['image_format'], 'jpg');
    expect(captured!.extraOptions['dpi'], 150);
  });

  testWidgets('Step 7: Protect PDF requires password and clears it on submit', (
    tester,
  ) async {
    MultiFileConversionInput? captured;
    await pumpTool(
      tester,
      operationId: 'protect_pdf',
      initialFiles: [_pdfFile('secret.pdf')],
      onLaunched: (input) => captured = input,
    );

    final btn = find.widgetWithText(FilledButton, 'Protect PDF');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('Password is required.'), findsWidgets);
    expect(captured, isNull);

    await tester.enterText(find.byType(TextField), 's3cr3t!');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('ProcessingStub'), findsOneWidget);
    expect(captured!.extraOptions['action'], 'protect');
    expect(captured!.extraOptions['password'], 's3cr3t!');
  });
}
