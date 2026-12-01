import 'dart:async';

import 'package:convertly_mobile/app.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/download_io_helper.dart';
import 'package:convertly_mobile/core/services/download_service.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeIntegrationDownloader implements DownloadService {
  @override
  Future<SavedFile> downloadFile({
    required String url,
    required String filename,
    String? mimeType,
    DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress?.call(100, 100);
    return SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: 'content://media/external/downloads/1',
      name: filename,
      sizeBytes: 100,
    );
  }

  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) async {}

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) async {}
}

class _ProcessingIntegrationPicker implements FilePickerService {
  @override
  Future<FilePickOutcome> pickAnyFile() async {
    return FilePickSuccess(
      PickedFileInfo(
        filename: 'photo.png',
        sizeBytes: 2048,
        declaredExtension: 'png',
        headerBytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        contentType: 'image/png',
        openStream: () => Stream.value([1, 2, 3, 4]),
      ),
    );
  }

  @override
  Future<FilePickOutcome> pickPhoto() async => const FilePickCancelled();

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => const MultiFilePickCancelled();
}

void main() {
  testWidgets(
    'End-to-end flow from Splash -> Home -> Setup -> Processing -> Result placeholder',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const catalog = FormatsCatalog(
        totalPairs: 1,
        pairs: [FormatPair(source: 'png', target: 'jpg', converter: 'pillow')],
        bySource: {
          'png': ['jpg'],
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
            formatsRepositoryProvider.overrideWithValue(
              FakeFormatsRepository(catalog: catalog),
            ),
            uploadRepositoryProvider.overrideWithValue(FakeUploadRepository()),
            jobsRepositoryProvider.overrideWithValue(FakeJobsRepository()),
            filePickerServiceProvider.overrideWithValue(
              _ProcessingIntegrationPicker(),
            ),
            downloadServiceProvider.overrideWithValue(
              _FakeIntegrationDownloader(),
            ),
            serverStatusProvider.overrideWith((ref) {
              final notifier = ServerStatusNotifier(
                healthRepository: ref.watch(healthRepositoryProvider),
                formatsService: ref.watch(formatsServiceProvider),
                listenToConnectivity: false,
              );
              unawaited(notifier.start());
              return notifier;
            }),
          ],
          child: const ConvertlyApp(),
        ),
      );

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Select Files'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Convert to JPG'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('Your file is ready!'), findsOneWidget);
      expect(find.text('Download File'), findsOneWidget);

      await tester.tap(find.text('Download File'));
      await tester.pumpAndSettle();
      expect(find.text('Open File'), findsOneWidget);

      await tester.tap(find.text('Convert another file'));
      await tester.pumpAndSettle();
      expect(find.text('Select Files'), findsOneWidget);
    },
  );
}
