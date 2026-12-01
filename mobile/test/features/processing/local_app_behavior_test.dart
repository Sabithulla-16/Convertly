import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/features/processing/presentation/processing_screen.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestLocalProcessingController extends ConversionController {
  _TestLocalProcessingController({
    required super.healthRepository,
    required super.formatsService,
    required super.uploadRepository,
    required super.jobsRepository,
    required super.prefs,
  }) {
    state = const ConversionProcessing(
      jobId: 'local_123',
      filename: 'data.json',
      sourceFormat: 'json',
      targetFormat: 'csv',
      sizeBytes: 1024,
      elapsedSeconds: 1,
      isLocal: true,
      currentItem: 1,
      totalItems: 2,
      progressFraction: 0.5,
    );
  }
}

void main() {
  testWidgets(
    'ProcessingScreen shows on-device copy and progress for local jobs without upload step',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            conversionControllerProvider.overrideWith(
              (ref) => _TestLocalProcessingController(
                healthRepository: FakeHealthRepository(),
                formatsService: formatsService,
                uploadRepository: FakeUploadRepository(),
                jobsRepository: FakeJobsRepository(),
                prefs: prefs,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ProcessingScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Processing on your device'), findsWidgets);
      expect(find.text('Item 1 of 2'), findsOneWidget);
      expect(find.textContaining('Uploading file'), findsNothing);
    },
  );

  testWidgets(
    'ConversionResultScreen hides expiry countdown for local jobs and shows Open/Share immediately',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.utc(2026, 11, 29, 12);
      final localJob = ConversionJob(
        id: 'local_999',
        status: BackendJobStatus.done,
        inputPath: '/tmp/in.json',
        outputPath: '/tmp/out.csv',
        sourceFormat: 'json',
        targetFormat: 'csv',
        originalFilename: 'data.json',
        sizeBytes: 512,
        createdAt: now,
        expiresAt: now.add(const Duration(days: 3650)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ConversionResultScreen(job: localJob),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Open File'), findsOneWidget);
      expect(find.text('Share File'), findsOneWidget);
      expect(find.text('Download File'), findsNothing);
      expect(find.textContaining('Deleted in'), findsNothing);
      expect(find.textContaining('Temporary link'), findsNothing);
    },
  );
}
