import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/download_io_helper.dart';
import 'package:convertly_mobile/core/services/download_service.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDownloadService implements DownloadService {
  _FakeDownloadService({this.shouldFail = false});

  bool shouldFail;
  bool opened = false;
  bool shared = false;

  @override
  Future<SavedFile> downloadFile({
    required String url,
    required String filename,
    String? mimeType,
    DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const NetworkError(
        friendlyMessage: 'Download failed.',
        nextAction: 'Retry.',
      );
    }
    onProgress?.call(50, 100);
    onProgress?.call(100, 100);
    return SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: 'content://media/external/downloads/42',
      name: filename,
      sizeBytes: 100,
    );
  }

  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) async {
    opened = true;
  }

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) async {
    shared = true;
  }
}

void main() {
  ConversionJob makeJob({
    BackendJobStatus status = BackendJobStatus.done,
    DateTime? expiresAt,
    List<String> warnings = const [],
  }) {
    final now = DateTime.now().toUtc();
    return ConversionJob(
      id: 'job-1',
      status: status,
      inputPath: 'in/report.pdf',
      outputPath: 'out/report.docx',
      sourceFormat: 'pdf',
      targetFormat: 'docx',
      originalFilename: 'report.pdf',
      sizeBytes: 1024,
      createdAt: now,
      expiresAt: expiresAt ?? now.add(const Duration(hours: 23, minutes: 30)),
      downloadUrl: 'https://example.com/report.docx',
      warnings: warnings,
    );
  }

  Future<void> pumpResult(
    WidgetTester tester, {
    required ConversionJob? job,
    required DownloadService downloadService,
    ThemeData? theme,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          downloadServiceProvider.overrideWithValue(downloadService),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: ConversionResultScreen(job: job),
        ),
      ),
    );
  }

  testWidgets(
    'ConversionResultScreen renders ready state, download -> open, and share in Light & Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final downloader = _FakeDownloadService();
        await pumpResult(
          tester,
          job: makeJob(warnings: const ['Best-effort conversion.']),
          downloadService: downloader,
          theme: theme,
        );

        expect(find.text('Your file is ready!'), findsOneWidget);
        expect(find.text('report.docx'), findsOneWidget);
        expect(find.text('Completed'), findsOneWidget);
        expect(find.text('Best-effort conversion.'), findsOneWidget);
        expect(find.textContaining('Deleted in 23h'), findsOneWidget);

        await tester.tap(find.text('Download File'));
        await tester.pumpAndSettle();

        expect(find.text('Saved to Downloads/Convertly'), findsOneWidget);
        expect(find.text('Open File'), findsOneWidget);
        await tester.tap(find.text('Open File'));
        await tester.pump();
        expect(downloader.opened, isTrue);

        await tester.tap(find.text('Share File'));
        await tester.pump();
        expect(downloader.shared, isTrue);
      }
    },
  );

  testWidgets(
    'ConversionResultScreen handles expired link and download error retry',
    (tester) async {
      final downloader = _FakeDownloadService(shouldFail: true);
      await pumpResult(
        tester,
        job: makeJob(),
        downloadService: downloader,
      );

      await tester.tap(find.text('Download File'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Download failed.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await pumpResult(
        tester,
        job: makeJob(
          expiresAt: DateTime.now().toUtc().subtract(
            const Duration(minutes: 5),
          ),
        ),
        downloadService: downloader,
      );
      expect(find.text('Download link expired'), findsWidgets);
    },
  );

  testWidgets('ConversionResultScreen guards against non-done jobs', (
    tester,
  ) async {
    await pumpResult(
      tester,
      job: makeJob(status: BackendJobStatus.processing),
      downloadService: _FakeDownloadService(),
    );
    expect(find.text('No completed conversion found.'), findsOneWidget);
  });
}
