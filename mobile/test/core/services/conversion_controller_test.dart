import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ConversionController', () {
    late SharedPreferences prefs;
    late FormatsService formatsService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      formatsService = FormatsService(
        repository: FakeFormatsRepository(
          catalog: const FormatsCatalog(
            totalPairs: 2,
            pairs: [
              FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
              FormatPair(
                source: 'pptx',
                target: 'pdf',
                converter: 'libreoffice',
              ),
            ],
            bySource: {
              'png': ['jpg'],
              'pptx': ['pdf'],
            },
          ),
        ),
        prefs: prefs,
      );
      await formatsService.refresh();
    });

    test('completes full happy path from idle to done', () async {
      if (!AppConfig.serverToolsEnabled) return;
      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: FakeJobsRepository(),
        prefs: prefs,
      );

      final states = <ConversionState>[];
      final removeListener = controller.addListener(states.add);

      await controller.startConversion(
        ConversionInput(
          filename: 'photo.png',
          sizeBytes: 2048,
          sourceFormat: 'png',
          targetFormat: 'jpg',
          contentType: 'image/png',
          openStream: () => Stream.value([1, 2, 3]),
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 1300));
      removeListener();

      expect(states.any((s) => s is ConversionValidating), isTrue);
      expect(states.any((s) => s is ConversionWakingServer), isTrue);
      expect(states.any((s) => s is ConversionUploading), isTrue);
      expect(states.any((s) => s is ConversionCreatingJob), isTrue);
      expect(states.any((s) => s is ConversionQueued), isTrue);
      expect(controller.state, isA<ConversionDone>());
      controller.dispose();
    });

    test('rejects 0-byte and oversized Office files immediately', () async {
      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: FakeJobsRepository(),
        prefs: prefs,
      );

      await controller.startConversion(
        ConversionInput(
          filename: 'empty.png',
          sizeBytes: 0,
          sourceFormat: 'png',
          targetFormat: 'jpg',
          contentType: 'image/png',
          openStream: () => const Stream.empty(),
        ),
      );
      expect(controller.state, isA<ConversionFailed>());
      expect((controller.state as ConversionFailed).canRetry, isFalse);

      await controller.startConversion(
        ConversionInput(
          filename: 'huge.pptx',
          sizeBytes: 22 * 1024 * 1024,
          sourceFormat: 'pptx',
          targetFormat: 'pdf',
          contentType:
              'application/vnd.openxmlformats-officedocument.presentationml.presentation',
          openStream: () => const Stream.empty(),
        ),
      );
      if (AppConfig.serverToolsEnabled) {
        final failed = controller.state as ConversionFailed;
        expect(failed.error, isA<ValidationError>());
        expect(failed.error.friendlyMessage, contains('15 MB'));
      } else {
        final failed = controller.state as ConversionFailed;
        expect(failed.error, isA<ValidationError>());
        expect(failed.error.friendlyMessage, contains('not supported'));
      }
      controller.dispose();
    });

    test('transitions to ConversionExpired on expired job', () async {
      if (!AppConfig.serverToolsEnabled) return;
      final now = DateTime.now().toUtc();
      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: FakeJobsRepository(
          onCreate: () async => ConversionJob(
            id: 'job-exp',
            status: BackendJobStatus.expired,
            inputPath: 'in/a.png',
            sourceFormat: 'png',
            targetFormat: 'jpg',
            originalFilename: 'a.png',
            sizeBytes: 100,
            createdAt: now,
            expiresAt: now,
          ),
        ),
        prefs: prefs,
      );

      await controller.startConversion(
        ConversionInput(
          filename: 'a.png',
          sizeBytes: 100,
          sourceFormat: 'png',
          targetFormat: 'jpg',
          contentType: 'image/png',
          openStream: () => Stream.value([1, 2]),
        ),
      );

      expect(controller.state, isA<ConversionExpired>());
      controller.dispose();
    });

    test('cancel sets ConversionCancelled and clears persisted job', () async {
      final controller = ConversionController(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        uploadRepository: FakeUploadRepository(),
        jobsRepository: FakeJobsRepository(),
        prefs: prefs,
      );

      await controller.cancel();
      expect(controller.state, isA<ConversionCancelled>());
      expect(prefs.getString('active_conversion_job_id'), isNull);
      controller.dispose();
    });
  });
}
