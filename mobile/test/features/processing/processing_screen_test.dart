import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/features/processing/presentation/processing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedConversionController extends ConversionController {
  _FixedConversionController({
    required super.healthRepository,
    required super.formatsService,
    required super.uploadRepository,
    required super.jobsRepository,
    required super.prefs,
    required ConversionState initialState,
  }) {
    state = initialState;
  }

  @override
  Future<void> startConversion(ConversionInput input) async {}

  @override
  Future<bool> resumePersistedJobIfAny() async => false;
}

void main() {
  Future<void> pumpProcessing(
    WidgetTester tester, {
    required ConversionState state,
    ThemeData? theme,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final formatsService = FormatsService(
      repository: FakeFormatsRepository(),
      prefs: prefs,
    );

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          conversionControllerProvider.overrideWith(
            (ref) => _FixedConversionController(
              healthRepository: FakeHealthRepository(),
              formatsService: formatsService,
              uploadRepository: FakeUploadRepository(),
              jobsRepository: FakeJobsRepository(),
              prefs: prefs,
              initialState: state,
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: const ProcessingScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'ProcessingScreen renders uploading, queued, and busy/slow states in Light & Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await pumpProcessing(
          tester,
          theme: theme,
          state: const ConversionUploading(
            filename: 'photo.png',
            sourceFormat: 'png',
            targetFormat: 'jpg',
            sentBytes: 512,
            totalBytes: 1024,
          ),
        );
        expect(find.text('Step 3 of 3'), findsOneWidget);
        expect(find.text('Uploading file...'), findsOneWidget);
        expect(find.text('50% uploaded'), findsOneWidget);
      }

      await pumpProcessing(
        tester,
        state: const ConversionProcessing(
          jobId: 'job-1',
          filename: 'photo.png',
          sourceFormat: 'png',
          targetFormat: 'jpg',
          sizeBytes: 1024,
          elapsedSeconds: 48,
          retryAfterSeconds: 5,
        ),
      );
      expect(find.text('Converting your file'), findsOneWidget);
      expect(find.text('Server is busy, retrying in 5s'), findsOneWidget);
      expect(
        find.text('Taking longer than usual. You can keep waiting or cancel.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('ProcessingScreen renders failed and expired views', (
    tester,
  ) async {
    await pumpProcessing(
      tester,
      state: const ConversionFailed(
        error: JobFailedError(friendlyMessage: 'Corrupt PDF'),
        canRetry: true,
        filename: 'broken.pdf',
        sourceFormat: 'pdf',
        targetFormat: 'docx',
      ),
    );
    expect(find.text('Conversion failed'), findsOneWidget);
    expect(find.text('Corrupt PDF'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Choose another format'), findsOneWidget);

    await pumpProcessing(
      tester,
      state: const ConversionExpired(message: 'Deleted after 24 hours.'),
    );
    expect(find.text('Conversion expired'), findsOneWidget);
    expect(find.text('Back to Home'), findsOneWidget);
  });
}
