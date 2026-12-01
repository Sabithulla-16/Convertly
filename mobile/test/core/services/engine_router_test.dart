import 'dart:async';
import 'dart:io';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/core/services/engine_router.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/services/remote_engine.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/data/repositories/formats_repository.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingFormatsRepository implements FormatsRepository {
  @override
  Future<FormatsCatalog> fetchFormats({CancelToken? cancelToken}) async {
    throw Exception('offline');
  }
}

Future<LocalIsolateCompleted> _echoHandler(
  LocalIsolateRequest request,
  void Function(int currentItem, int totalItems, double fraction) onProgress,
) async {
  onProgress(1, request.inputPaths.length, 0.5);
  final inputBytes = await File(request.inputPaths.first).readAsBytes();
  final outFile = File(request.outputPath);
  await outFile.writeAsBytes(inputBytes);
  onProgress(request.inputPaths.length, request.inputPaths.length, 1);
  return LocalIsolateCompleted(
    outputPath: outFile.path,
    outputSizeBytes: inputBytes.length,
  );
}

Future<LocalIsolateCompleted> _slowHandler(
  LocalIsolateRequest request,
  void Function(int currentItem, int totalItems, double fraction) onProgress,
) async {
  onProgress(1, 2, 0.2);
  await Future<void>.delayed(const Duration(seconds: 5));
  return LocalIsolateCompleted(
    outputPath: request.outputPath,
    outputSizeBytes: 0,
  );
}

void main() {
  late SharedPreferences prefs;
  late FormatsService formatsService;
  late RemoteEngine remoteEngine;
  late LocalEngine localEngine;
  late EngineRouter router;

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
              source: 'docx',
              target: 'pdf',
              converter: 'office_libreoffice',
            ),
          ],
          bySource: {
            'png': ['jpg'],
            'docx': ['pdf'],
          },
        ),
      ),
      prefs: prefs,
    );
    await formatsService.refresh();

    localEngine = LocalEngine(
      handlers: {
        'png->jpg': _echoHandler,
        'json->csv': _slowHandler,
        'op:merge:pdf->pdf': _echoHandler,
        'html->pdf': _echoHandler,
      },
    );
    remoteEngine = RemoteEngine(
      healthRepository: FakeHealthRepository(),
      formatsService: formatsService,
      uploadRepository: FakeUploadRepository(),
      jobsRepository: FakeJobsRepository(),
      prefs: prefs,
    );
    router = EngineRouter(
      localEngine: localEngine,
      remoteEngine: remoteEngine,
      formatsService: formatsService,
    );
  });

  tearDown(() {
    localEngine.dispose();
    remoteEngine.dispose();
  });

  group('EngineRouter', () {
    test('routes Class A tools to LocalEngine even when online', () {
      expect(router.route('png', 'jpg'), same(localEngine));
      expect(router.route('json', 'csv'), same(localEngine));
      expect(
        router.route('pdf', 'pdf', action: 'merge'),
        same(localEngine),
      );
    });

    test(
      'routes Class B tools to RemoteEngine only when server tools enabled',
      () {
        if (AppConfig.serverToolsEnabled) {
          expect(router.route('docx', 'pdf'), same(remoteEngine));
        } else {
          expect(router.route('docx', 'pdf'), isNull);
        }
      },
    );

    test('returns null for unsupported pairs', () {
      expect(router.route('exe', 'pdf'), isNull);
    });

    test('respects ClassCPolicy for localWithCaveat tools', () {
      if (!AppConfig.serverToolsEnabled) {
        expect(router.route('pdf', 'pdf', action: 'compress'), isNull);
        expect(router.route('html', 'pdf'), same(localEngine));
        return;
      }
      final serverRouter = EngineRouter(
        localEngine: localEngine,
        remoteEngine: remoteEngine,
        formatsService: formatsService,
        classCPolicy: ClassCPolicy.preferServer,
      );
      expect(
        router.route('pdf', 'pdf', action: 'compress'),
        same(localEngine),
      );
      expect(
        serverRouter.route('pdf', 'pdf', action: 'compress'),
        isNull, // not in mocked remote catalog above
      );
    });
  });

  group('LocalEngine', () {
    test(
      'runs conversion in isolate, streams from disk, and completes',
      () async {
        final states = await localEngine.convert([
          ConversionInput(
            filename: 'photo.png',
            sizeBytes: 4,
            sourceFormat: 'png',
            targetFormat: 'jpg',
            contentType: 'image/png',
            openStream: () => Stream.value([1, 2, 3, 4]),
          ),
        ]).toList();

        expect(states.first, isA<ConversionValidating>());
        expect(states.any((s) => s is ConversionProcessing), isTrue);
        expect(states.last, isA<ConversionDone>());

        final done = states.last as ConversionDone;
        expect(done.job.sizeBytes, 4);
        expect(File(done.job.outputPath!).existsSync(), isTrue);
      },
    );

    test('enforces per-operation size limits', () async {
      final states = await localEngine.convert([
        ConversionInput(
          filename: 'huge.png',
          sizeBytes: 100 * 1024 * 1024,
          sourceFormat: 'png',
          targetFormat: 'jpg',
          contentType: 'image/png',
          openStream: () => const Stream.empty(),
        ),
      ]).toList();

      expect(states.last, isA<ConversionFailed>());
    });

    test('supports immediate cancellation', () async {
      final controller = localEngine.convert([
        ConversionInput(
          filename: 'data.json',
          sizeBytes: 2,
          sourceFormat: 'json',
          targetFormat: 'csv',
          contentType: 'application/json',
          openStream: () => Stream.value([123, 125]),
        ),
      ]);

      final emitted = <ConversionState>[];
      final completer = Completer<void>();
      late final StreamSubscription<ConversionState> sub;
      sub = controller.listen(
        (state) async {
          emitted.add(state);
          if (state is ConversionProcessing) {
            await localEngine.cancel();
          }
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
      );

      await completer.future;
      await sub.cancel();
      expect(emitted.any((s) => s is ConversionProcessing), isTrue);
      expect(emitted.any((s) => s is ConversionDone), isFalse);
    });
  });

  group('ToolAvailability', () {
    test('local tools are always available even when offline', () {
      final availability = ToolAvailability.compute(
        executionClass: ToolExecutionClass.local,
        serverStatus: const ServerOffline(),
      );
      expect(availability.status, ToolAvailabilityStatus.available);
      expect(availability.isEnabled, isTrue);
      expect(availability.isLocked, isFalse);
    });

    test(
      'server tools reflect ServerReady, ServerChecking/Waking, ServerOffline',
      () {
        expect(
          ToolAvailability.compute(
            executionClass: ToolExecutionClass.serverOnly,
            serverStatus: const ServerReady(
              health: HealthStatus(
                status: 'ok',
                appName: 'Convertly',
                version: '1.0.0',
                environment: 'test',
                maxFileSizeMb: 50,
                fileTtlHours: 24,
              ),
            ),
          ).status,
          ToolAvailabilityStatus.available,
        );

        final connecting = ToolAvailability.compute(
          executionClass: ToolExecutionClass.serverOnly,
          serverStatus: const ServerWaking(elapsedSeconds: 4),
        );
        expect(connecting.status, ToolAvailabilityStatus.serverConnecting);
        expect(connecting.statusNote, 'Server starting');
        expect(connecting.isEnabled, isTrue);

        final locked = ToolAvailability.compute(
          executionClass: ToolExecutionClass.serverOnly,
          serverStatus: const ServerOffline(),
        );
        expect(locked.status, ToolAvailabilityStatus.needsInternet);
        expect(locked.statusNote, 'Needs internet');
        expect(locked.isLocked, isTrue);
        expect(locked.isEnabled, isFalse);
      },
    );
  });

  group('FormatsCatalogNotifier snapshot fallback', () {
    test(
      'uses BundledFormatsSnapshot on first launch with no cache or network',
      () async {
        SharedPreferences.setMockInitialValues({});
        final emptyPrefs = await SharedPreferences.getInstance();
        final offlineService = FormatsService(
          repository: _ThrowingFormatsRepository(),
          prefs: emptyPrefs,
        );
        final notifier = FormatsCatalogNotifier(offlineService);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(notifier.state, isA<FormatsLoaded>());
        final loaded = notifier.state as FormatsLoaded;
        expect(loaded.isOfflineCache, AppConfig.serverToolsEnabled);
        expect(loaded.catalog.isSnapshot, isTrue);
        expect(
          loaded.catalog.pairs.any(
            (p) => p.source == 'docx' && p.target == 'pdf',
          ),
          AppConfig.serverToolsEnabled,
        );
        expect(
          loaded.catalog.pairs.any(
            (p) => p.source == 'json' && p.target == 'csv',
          ),
          isTrue,
        );
      },
    );
  });
}
