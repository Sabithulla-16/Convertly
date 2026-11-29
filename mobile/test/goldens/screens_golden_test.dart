@Tags(['golden'])
library;

import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:convertly_mobile/features/processing/presentation/processing_screen.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:convertly_mobile/features/settings/presentation/settings_screen.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:convertly_mobile/features/splash/presentation/splash_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/category_detail_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tools_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedFormatsNotifier extends FormatsCatalogNotifier {
  _FixedFormatsNotifier(super._service, FormatsCatalogState fixedState) {
    state = fixedState;
  }

  @override
  Future<void> load({bool forceRefresh = false}) async {}
}

class _FixedConversionController extends ConversionController {
  _FixedConversionController({
    required super.healthRepository,
    required super.formatsService,
    required super.uploadRepository,
    required super.jobsRepository,
    required super.prefs,
  }) {
    state = const ConversionUploading(
      filename: 'report.pdf',
      sourceFormat: 'pdf',
      targetFormat: 'txt',
      sentBytes: 45,
      totalBytes: 100,
    );
  }

  @override
  Future<void> startConversion(ConversionInput input) async {}

  @override
  Future<bool> resumePersistedJobIfAny() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  const catalog = FormatsCatalog(
    totalPairs: 2,
    pairs: [
      FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
      FormatPair(source: 'pdf', target: 'txt', converter: 'pdf_tools'),
    ],
    bySource: {
      'png': ['jpg'],
      'pdf': ['txt'],
    },
  );

  final fixedNow = DateTime.utc(2026, 11, 29, 12);
  final sampleFile = PickedFileInfo(
    filename: 'report.pdf',
    sizeBytes: 2048,
    declaredExtension: 'pdf',
    headerBytes: const [0x25, 0x50, 0x44, 0x46],
    contentType: 'application/pdf',
    openStream: () => const Stream.empty(),
  );
  final sampleJob = ConversionJob(
    id: 'job-golden',
    status: BackendJobStatus.done,
    inputPath: 'in/report.pdf',
    outputPath: 'out/report.txt',
    sourceFormat: 'pdf',
    targetFormat: 'txt',
    originalFilename: 'report.pdf',
    sizeBytes: 2048,
    createdAt: fixedNow,
    expiresAt: fixedNow.add(const Duration(hours: 24)),
    downloadUrl: 'https://example.com/report.txt',
  );

  final screens = <({String name, Widget widget})>[
    (name: '00_splash', widget: const SplashScreen()),
    (name: '01_home', widget: const HomeScreen()),
    (name: '02_setup', widget: ConversionSetupScreen(initialFile: sampleFile)),
    (name: '03_processing', widget: const ProcessingScreen()),
    (
      name: '04_result',
      widget: ConversionResultScreen(
        job: sampleJob,
        nowProvider: () => fixedNow,
      ),
    ),
    (name: '05_tools', widget: const ToolsScreen()),
    (name: '06_settings', widget: const SettingsScreen()),
    (
      name: '07_category_detail',
      widget: const CategoryDetailScreen(categoryId: 'pdf'),
    ),
  ];

  for (final entry in screens) {
    for (final mode in [
      (label: 'light', theme: AppTheme.light()),
      (label: 'dark', theme: AppTheme.dark()),
    ]) {
      testWidgets('Golden ${entry.name} (${mode.label})', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final formatsService = FormatsService(
          repository: FakeFormatsRepository(catalog: catalog),
          prefs: prefs,
        );
        await formatsService.refresh();

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
              formatsCatalogProvider.overrideWith(
                (ref) => _FixedFormatsNotifier(
                  formatsService,
                  const FormatsLoaded(catalog: catalog, isOfflineCache: false),
                ),
              ),
              serverStatusProvider.overrideWith(
                (ref) => ServerStatusNotifier(
                  healthRepository: FakeHealthRepository(),
                  formatsService: formatsService,
                  listenToConnectivity: false,
                ),
              ),
              conversionControllerProvider.overrideWith(
                (ref) => _FixedConversionController(
                  healthRepository: FakeHealthRepository(),
                  formatsService: formatsService,
                  uploadRepository: FakeUploadRepository(),
                  jobsRepository: FakeJobsRepository(),
                  prefs: prefs,
                ),
              ),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: mode.theme,
              home: entry.widget,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('files/${entry.name}_${mode.label}.png'),
        );
      });
    }
  }
}
