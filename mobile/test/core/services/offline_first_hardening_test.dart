import 'dart:convert';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_converters/local_converters_registry.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:convertly_mobile/domain/models/signed_upload.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyHealthRepository implements HealthRepository {
  int calls = 0;
  @override
  Future<HealthStatus> checkHealth({CancelToken? cancelToken}) async {
    calls++;
    throw StateError('Network must not be called for Class A conversions');
  }
}

class _SpyUploadRepository implements UploadRepository {
  int calls = 0;
  @override
  Future<SignedUpload> signUpload({
    required String filename,
    required int sizeBytes,
    CancelToken? cancelToken,
  }) async {
    calls++;
    throw StateError('Network must not be called for Class A conversions');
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
    calls++;
    throw StateError('Network must not be called for Class A conversions');
  }
}

class _SpyJobsRepository implements JobsRepository {
  int calls = 0;
  @override
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  }) async {
    calls++;
    throw StateError('Network must not be called for Class A conversions');
  }

  @override
  Future<ConversionJob> getJob(String jobId, {CancelToken? cancelToken}) async {
    calls++;
    throw StateError('Network must not be called for Class A conversions');
  }
}

class _MutableServerNotifier extends ServerStatusNotifier {
  _MutableServerNotifier({
    required super.healthRepository,
    required super.formatsService,
    required ServerStatusState initial,
  }) : super(listenToConnectivity: false) {
    state = initial;
  }

  // ignore: use_setters_to_change_properties, test helper method
  void emit(ServerStatusState next) => state = next;
}

void main() {
  test('Class A conversion never makes a network request', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final spyHealth = _SpyHealthRepository();
    final spyUpload = _SpyUploadRepository();
    final spyJobs = _SpyJobsRepository();
    final formatsService = FormatsService(
      repository: FakeFormatsRepository(),
      prefs: prefs,
    );
    final localEngine = LocalEngine(
      handlers: LocalConvertersRegistry.buildHandlers(),
    );

    final controller = ConversionController(
      healthRepository: spyHealth,
      formatsService: formatsService,
      uploadRepository: spyUpload,
      jobsRepository: spyJobs,
      prefs: prefs,
      localEngine: localEngine,
    );

    final bytes = utf8.encode('[{"a":1}]');
    await controller.startConversion(
      ConversionInput(
        filename: 'test.json',
        sizeBytes: bytes.length,
        sourceFormat: 'json',
        targetFormat: 'csv',
        contentType: 'application/json',
        openStream: () => Stream.value(bytes),
      ),
    );

    expect(controller.state, isA<ConversionDone>());
    expect(spyHealth.calls, 0);
    expect(spyUpload.calls, 0);
    expect(spyJobs.calls, 0);
    controller.dispose();
  });

  testWidgets(
    'Offline start locks Office tools, waking shows Server starting, ready unlocks live',
    (tester) async {
      if (!AppConfig.serverToolsEnabled) return;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );
      final serverNotifier = _MutableServerNotifier(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        initial: const ServerOffline(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            formatsServiceProvider.overrideWithValue(formatsService),
            serverStatusProvider.overrideWith((_) => serverNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Offline: Office Converter is locked; PDF/Image/Data are available.
      expect(find.text('Needs internet'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Office Converter, needs internet, unavailable'),
        findsOneWidget,
      );

      // Server waking: Office Converter is enabled with "Server starting" note.
      serverNotifier.emit(const ServerWaking(elapsedSeconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Needs internet'), findsNothing);
      expect(find.text('Server starting'), findsOneWidget);

      // Server down (unreachable): locked again.
      serverNotifier.emit(const ServerUnreachable());
      await tester.pumpAndSettle();
      expect(find.text('Needs internet'), findsOneWidget);

      // Ready: unlocked live.
      serverNotifier.emit(
        const ServerReady(
          health: HealthStatus(
            status: 'ok',
            appName: 'Convertly',
            version: '1.0.0',
            environment: 'test',
            maxFileSizeMb: 50,
            fileTtlHours: 24,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Needs internet'), findsNothing);
      expect(find.text('Server starting'), findsNothing);
    },
  );

  testWidgets(
    'Golden locked card in Light, Dark, and 200% text scale',
    tags: const ['golden'],
    (tester) async {
      for (final mode in ['light', 'dark', 'scale200']) {
        final isDark = mode == 'dark';
        final scale = mode == 'scale200' ? 2.0 : 1.0;

        await tester.binding.setSurfaceSize(const Size(360, 180));
        await tester.pumpWidget(
          MaterialApp(
            theme: isDark ? AppTheme.dark() : AppTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ToolAvailabilityCard(
                    toolName: 'Office Converter',
                    availability: const ToolAvailability(
                      status: ToolAvailabilityStatus.needsInternet,
                      executionClass: ToolExecutionClass.serverOnly,
                      statusNote: 'Needs internet',
                    ),
                    onTap: () {},
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(Icons.description),
                          SizedBox(width: 12),
                          Expanded(child: Text('Office Converter')),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('../../goldens/files/locked_card_$mode.png'),
        );
      }
      await tester.binding.setSurfaceSize(null);
    },
  );
}
