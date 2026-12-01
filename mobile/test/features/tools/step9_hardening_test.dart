import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:convertly_mobile/domain/models/signed_upload.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/tools/presentation/tool_operation_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/multi_file_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFilePicker implements FilePickerService {
  _FakeFilePicker({this.multiOutcome = const MultiFilePickCancelled()});
  final MultiFilePickOutcome multiOutcome;

  @override
  Future<FilePickOutcome> pickAnyFile() async => const FilePickCancelled();

  @override
  Future<FilePickOutcome> pickPhoto() async => const FilePickCancelled();

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => multiOutcome;
}

class _SequencedUploadRepo implements UploadRepository {
  _SequencedUploadRepo({this.failOnCallIndex});

  final int? failOnCallIndex;
  int callCount = 0;

  @override
  Future<SignedUpload> signUpload({
    required String filename,
    required int sizeBytes,
    CancelToken? cancelToken,
  }) async {
    return SignedUpload(
      uploadUrl: 'https://upload.example/$filename',
      objectPath: 'uploads/$filename',
      bucket: 'uploads',
      sanitizedFilename: filename,
      sourceFormat: 'pdf',
      expiresInSeconds: 300,
    );
  }

  @override
  Future<void> uploadToSignedUrl({
    required String uploadUrl,
    required Stream<List<int>> Function() openStream,
    required int sizeBytes,
    required String contentType,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    callCount++;
    if (failOnCallIndex != null && callCount == failOnCallIndex) {
      throw const NetworkError(friendlyMessage: 'Connection lost mid-upload.');
    }
    await for (final _ in openStream()) {}
    onProgress?.call(sizeBytes, sizeBytes);
  }
}

class _SequencedJobsRepo implements JobsRepository {
  _SequencedJobsRepo(this._responses);

  final List<Object> _responses;
  int _index = 0;

  @override
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  }) async {
    return _next();
  }

  @override
  Future<ConversionJob> getJob(
    String jobId, {
    CancelToken? cancelToken,
  }) async {
    return _next();
  }

  ConversionJob _next() {
    final item =
        _responses[_index < _responses.length ? _index : _responses.length - 1];
    _index++;
    if (item is Exception) throw item;
    return item as ConversionJob;
  }
}

class _AlwaysOkHealthRepo implements HealthRepository {
  @override
  Future<HealthStatus> checkHealth({CancelToken? cancelToken}) async =>
      const HealthStatus(
        status: 'ok',
        appName: 'Convertly',
        version: '1.0.0',
        environment: 'test',
        maxFileSizeMb: 50,
        fileTtlHours: 24,
      );
}

PickedFileInfo _pdf(String name, {int sizeBytes = 1024}) => PickedFileInfo(
  filename: name,
  sizeBytes: sizeBytes,
  declaredExtension: 'pdf',
  headerBytes: const [0x25, 0x50, 0x44, 0x46, 0x2D],
  contentType: 'application/pdf',
  openStream: () => Stream.value(const [0x25, 0x50, 0x44, 0x46, 0x2D]),
);

void main() {
  const testCatalog = FormatsCatalog(
    totalPairs: 2,
    pairs: [
      FormatPair(source: 'pdf', target: 'pdf', converter: 'pdf_toolkit'),
      FormatPair(source: 'pdf', target: 'zip', converter: 'pdf_toolkit'),
    ],
    bySource: {
      'pdf': ['pdf', 'zip'],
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

  testWidgets(
    'Step 9 Responsive & A11y: ToolOperationScreen renders at 360dp + 200% text in Light & Dark without overflow',
    (tester) async {
      final formatsService = await buildFormatsService();
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = errors.add;

      try {
        for (final theme in [AppTheme.light(), AppTheme.dark()]) {
          for (final opId in ['merge_pdf', 'split_pdf', 'rotate_pdf']) {
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(prefs),
                  formatsServiceProvider.overrideWithValue(formatsService),
                  filePickerServiceProvider.overrideWithValue(
                    _FakeFilePicker(),
                  ),
                ],
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(360, 720),
                    textScaler: TextScaler.linear(2),
                  ),
                  child: MaterialApp(
                    theme: theme,
                    home: ToolOperationScreen(
                      operationId: opId,
                      initialFiles: opId == 'merge_pdf'
                          ? [_pdf('a.pdf'), _pdf('b.pdf')]
                          : [_pdf('doc.pdf')],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          }
        }
        expect(errors, isEmpty);
      } finally {
        FlutterError.onError = oldHandler;
      }
    },
  );

  testWidgets(
    'Step 9 Error pass: removing down to 1 file in Merge blocks submit & mixed types rejected',
    (tester) async {
      final formatsService = await buildFormatsService();
      final prefs = await SharedPreferences.getInstance();

      final mixedPng = PickedFileInfo(
        filename: 'photo.png',
        sizeBytes: 1024,
        declaredExtension: 'png',
        headerBytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        contentType: 'image/png',
        openStream: () => const Stream.empty(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            formatsServiceProvider.overrideWithValue(formatsService),
            filePickerServiceProvider.overrideWithValue(
              _FakeFilePicker(multiOutcome: MultiFilePickSuccess([mixedPng])),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ToolOperationScreen(
              operationId: 'merge_pdf',
              initialFiles: [_pdf('a.pdf'), _pdf('b.pdf')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Remove second file down to 1
      await tester.tap(find.byTooltip('Remove b.pdf'));
      await tester.pumpAndSettle();

      final mergeBtn = find.widgetWithText(FilledButton, 'Merge PDF');
      await tester.ensureVisible(mergeBtn);
      await tester.pumpAndSettle();
      await tester.tap(mergeBtn);
      await tester.pumpAndSettle();
      expect(find.text('Please select at least 2 files.'), findsOneWidget);

      // Try adding mixed file type (PNG)
      await tester.tap(find.text('Add PDFs'));
      await tester.pumpAndSettle();
      expect(
        find.text('"photo.png" is not a supported PDF file.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Step 9 A11y: MultiFilePicker has >=48dp touch targets and position labels',
    (tester) async {
      final files = [_pdf('f1.pdf'), _pdf('f2.pdf')];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MultiFilePicker(
              files: files,
              maxTotalBytes: 50 * 1024 * 1024,
              maxFiles: 20,
              onAddFiles: () {},
              onRemoveAt: (_) {},
              onReorder: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final moveDownSize = tester.getSize(find.byTooltip('Move down').first);
      final removeSize = tester.getSize(find.byTooltip('Remove f1.pdf'));
      expect(moveDownSize.width, greaterThanOrEqualTo(48));
      expect(moveDownSize.height, greaterThanOrEqualTo(48));
      expect(removeSize.width, greaterThanOrEqualTo(48));
      expect(removeSize.height, greaterThanOrEqualTo(48));
      expect(find.bySemanticsLabel(RegExp('File 1 of 2')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('File 2 of 2')), findsOneWidget);
    },
  );

  group('Step 9 Controller Hardening (503, network drop, resume, streaming)', () {
    if (!AppConfig.serverToolsEnabled) return;
    test(
      'airplane mode mid-upload of 2nd file produces retryable NetworkError',
      () async {
        final formatsService = await buildFormatsService();
        final prefs = await SharedPreferences.getInstance();
        final controller = ConversionController(
          healthRepository: _AlwaysOkHealthRepo(),
          formatsService: formatsService,
          uploadRepository: _SequencedUploadRepo(failOnCallIndex: 2),
          jobsRepository: _SequencedJobsRepo(const []),
          prefs: prefs,
        );
        addTearDown(controller.dispose);

        await controller.startMultiFileConversion([
          ConversionInput(
            filename: 'a.pdf',
            sizeBytes: 100,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () => Stream.value([1, 2, 3]),
          ),
          ConversionInput(
            filename: 'b.pdf',
            sizeBytes: 100,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () => Stream.value([4, 5, 6]),
          ),
        ]);

        expect(controller.state, isA<ConversionFailed>());
        final failed = controller.state as ConversionFailed;
        expect(failed.error, isA<NetworkError>());
        expect(failed.canRetry, isTrue);
      },
    );

    test(
      'encrypted/corrupt PDF job failure surfaces backend message + Remove this file',
      () async {
        final formatsService = await buildFormatsService();
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.utc(2026, 11, 29);
        final controller = ConversionController(
          healthRepository: _AlwaysOkHealthRepo(),
          formatsService: formatsService,
          uploadRepository: _SequencedUploadRepo(),
          jobsRepository: _SequencedJobsRepo([
            ConversionJob(
              id: 'j1',
              status: BackendJobStatus.failed,
              inputPath: 'uploads/corrupt.pdf',
              sourceFormat: 'pdf',
              targetFormat: 'pdf',
              originalFilename: 'corrupt.pdf',
              sizeBytes: 100,
              errorMessage: 'Failed to merge PDFs: damaged xref table',
              createdAt: now,
              expiresAt: now.add(const Duration(hours: 24)),
            ),
          ]),
          prefs: prefs,
        );
        addTearDown(controller.dispose);

        await controller.startMultiFileConversion([
          ConversionInput(
            filename: 'corrupt.pdf',
            sizeBytes: 100,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () => Stream.value([1, 2, 3]),
          ),
        ]);

        final failed = controller.state as ConversionFailed;
        expect(failed.error.friendlyMessage, contains('damaged xref table'));
        expect(failed.error.nextAction, 'Remove this file and try again.');
      },
    );

    test(
      '503 with Retry-After mid-flow sets retryAfterSeconds countdown',
      () async {
        final formatsService = await buildFormatsService();
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.utc(2026, 11, 29);
        final controller = ConversionController(
          healthRepository: _AlwaysOkHealthRepo(),
          formatsService: formatsService,
          uploadRepository: _SequencedUploadRepo(),
          jobsRepository: _SequencedJobsRepo([
            ConversionJob(
              id: 'j-503',
              status: BackendJobStatus.queued,
              inputPath: 'uploads/a.pdf',
              sourceFormat: 'pdf',
              targetFormat: 'pdf',
              originalFilename: 'a.pdf',
              sizeBytes: 100,
              createdAt: now,
              expiresAt: now.add(const Duration(hours: 24)),
            ),
            const ServerBusyError(retryAfterSeconds: 4),
          ]),
          prefs: prefs,
        );
        addTearDown(controller.dispose);

        await controller.startMultiFileConversion([
          ConversionInput(
            filename: 'a.pdf',
            sizeBytes: 100,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () => Stream.value([1, 2, 3]),
          ),
        ]);
        // Wait past 1s initial poll timer
        await Future<void>.delayed(const Duration(milliseconds: 1200));

        expect(controller.state, isA<ConversionQueued>());
        expect(
          (controller.state as ConversionQueued).retryAfterSeconds,
          isNotNull,
        );
      },
    );

    test('app killed mid-job resumes persisted job ID on reopen', () async {
      SharedPreferences.setMockInitialValues({
        'active_conversion_job_id': 'persisted-job-123',
      });
      final prefs = await SharedPreferences.getInstance();
      final formatsService = await buildFormatsService();
      final now = DateTime.utc(2026, 11, 29);
      final controller = ConversionController(
        healthRepository: _AlwaysOkHealthRepo(),
        formatsService: formatsService,
        uploadRepository: _SequencedUploadRepo(),
        jobsRepository: _SequencedJobsRepo([
          ConversionJob(
            id: 'persisted-job-123',
            status: BackendJobStatus.done,
            inputPath: 'uploads/a.pdf',
            outputPath: 'outputs/a.pdf',
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            originalFilename: 'a.pdf',
            sizeBytes: 100,
            createdAt: now,
            expiresAt: now.add(const Duration(hours: 24)),
            downloadUrl: 'https://example.com/a.pdf',
          ),
        ]),
        prefs: prefs,
      );
      addTearDown(controller.dispose);

      final resumed = await controller.resumePersistedJobIfAny();
      expect(resumed, isTrue);
      expect(controller.state, isA<ConversionDone>());
    });

    test(
      'sequential streaming never opens next file stream until previous finishes',
      () async {
        final formatsService = await buildFormatsService();
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.utc(2026, 11, 29);
        final openedOrder = <String>[];

        final controller = ConversionController(
          healthRepository: _AlwaysOkHealthRepo(),
          formatsService: formatsService,
          uploadRepository: _SequencedUploadRepo(),
          jobsRepository: _SequencedJobsRepo([
            ConversionJob(
              id: 'stream-job',
              status: BackendJobStatus.done,
              inputPath: 'uploads/1.pdf',
              outputPath: 'outputs/merged.pdf',
              sourceFormat: 'pdf',
              targetFormat: 'pdf',
              originalFilename: '1.pdf',
              sizeBytes: 2048,
              createdAt: now,
              expiresAt: now.add(const Duration(hours: 24)),
              downloadUrl: 'https://example.com/merged.pdf',
            ),
          ]),
          prefs: prefs,
        );
        addTearDown(controller.dispose);

        await controller.startMultiFileConversion([
          ConversionInput(
            filename: '1.pdf',
            sizeBytes: 1024,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () {
              openedOrder.add('1.pdf');
              return Stream.value([1, 2, 3]);
            },
          ),
          ConversionInput(
            filename: '2.pdf',
            sizeBytes: 1024,
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            contentType: 'application/pdf',
            openStream: () {
              openedOrder.add('2.pdf');
              return Stream.value([4, 5, 6]);
            },
          ),
        ]);

        expect(openedOrder, ['1.pdf', '2.pdf']);
        expect(controller.state, isA<ConversionDone>());
      },
    );
  });
}
