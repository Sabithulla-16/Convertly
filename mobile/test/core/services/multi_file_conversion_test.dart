import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CapturingJobsRepository implements JobsRepository {
  Map<String, dynamic>? capturedOptions;

  @override
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  }) async {
    capturedOptions = options;
    final now = DateTime.now().toUtc();
    return ConversionJob(
      id: 'multi-job-1',
      status: BackendJobStatus.done,
      inputPath: inputPath,
      outputPath: 'out/merged.pdf',
      sourceFormat: 'pdf',
      targetFormat: targetFormat,
      originalFilename: originalFilename,
      sizeBytes: sizeBytes,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
      downloadUrl: 'https://example.com/merged.pdf',
    );
  }

  @override
  Future<ConversionJob> getJob(String jobId, {CancelToken? cancelToken}) {
    throw UnimplementedError();
  }
}

void main() {
  group('ConversionController multi-file', () {
    late SharedPreferences prefs;
    late FormatsService formatsService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      formatsService = FormatsService(
        repository: FakeFormatsRepository(
          catalog: const FormatsCatalog(
            totalPairs: 1,
            pairs: [
              FormatPair(
                source: 'pdf',
                target: 'pdf',
                converter: 'pdf_toolkit',
              ),
            ],
            bySource: {
              'pdf': ['pdf'],
            },
          ),
        ),
        prefs: prefs,
      );
      await formatsService.refresh();
    });

    test(
      'uploads multiple files sequentially and passes extra_input_paths',
      () async {
        if (!AppConfig.serverToolsEnabled) return;
        final jobsRepo = _CapturingJobsRepository();
        final controller = ConversionController(
          healthRepository: FakeHealthRepository(),
          formatsService: formatsService,
          uploadRepository: FakeUploadRepository(),
          jobsRepository: jobsRepo,
          prefs: prefs,
        );

        final states = <ConversionState>[];
        final remove = controller.addListener(states.add);

        await controller.startMultiFileConversion(
          [
            ConversionInput(
              filename: 'a.pdf',
              sizeBytes: 1000,
              sourceFormat: 'pdf',
              targetFormat: 'pdf',
              contentType: 'application/pdf',
              openStream: () => Stream.value([1, 2]),
            ),
            ConversionInput(
              filename: 'b.pdf',
              sizeBytes: 2000,
              sourceFormat: 'pdf',
              targetFormat: 'pdf',
              contentType: 'application/pdf',
              openStream: () => Stream.value([3, 4]),
            ),
          ],
          extraOptions: {'action': 'merge'},
        );
        remove();

        final uploads = states.whereType<ConversionUploading>().toList();
        expect(
          uploads.any((u) => u.currentFileIndex == 1 && u.totalFiles == 2),
          isTrue,
        );
        expect(
          uploads.any((u) => u.currentFileIndex == 2 && u.totalFiles == 2),
          isTrue,
        );
        expect(jobsRepo.capturedOptions?['action'], 'merge');
        expect(jobsRepo.capturedOptions?['extra_input_paths'], [
          'uploads/test/b.pdf',
        ]);
        expect(controller.state, isA<ConversionDone>());
        controller.dispose();
      },
    );

    test('rejects multi-file batch exceeding overall 50 MB limit', () async {
      if (!AppConfig.serverToolsEnabled) return;
      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: _CapturingJobsRepository(),
        prefs: prefs,
      );

      await controller.startMultiFileConversion([
        ConversionInput(
          filename: 'a.pdf',
          sizeBytes: 30 * 1024 * 1024,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => const Stream.empty(),
        ),
        ConversionInput(
          filename: 'b.pdf',
          sizeBytes: 25 * 1024 * 1024,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => const Stream.empty(),
        ),
      ]);

      expect(controller.state, isA<ConversionFailed>());
      final failed = controller.state as ConversionFailed;
      expect(failed.error, isA<ValidationError>());
      expect(failed.error.friendlyMessage, contains('exceeds the 50 MB limit'));
      controller.dispose();
    });
  });
}
