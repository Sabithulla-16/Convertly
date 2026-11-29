import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:convertly_mobile/features/settings/presentation/settings_screen.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/category_detail_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tools_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedFormatsNotifier extends FormatsCatalogNotifier {
  _FixedFormatsNotifier(super._service, FormatsCatalogState fixedState) {
    state = fixedState;
  }

  @override
  Future<void> load({bool forceRefresh = false}) async {}
}

void main() {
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

  Future<void> verifyScreenAtSize(
    WidgetTester tester, {
    required Widget screen,
    required Size size,
    required double textScale,
    required ThemeData theme,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final formatsService = FormatsService(
      repository: FakeFormatsRepository(catalog: catalog),
      prefs: prefs,
    );
    await formatsService.refresh();

    tester.view.physicalSize = size;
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
        ],
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: '${screen.runtimeType} at $size scale=$textScale',
    );
  }

  testWidgets(
    'All main screens render without overflow at 360dp (200% text), 411dp, and 800dp tablet in Light & Dark',
    (tester) async {
      final now = DateTime.now().toUtc();
      final sampleFile = PickedFileInfo(
        filename: 'quarterly_financial_report_2026_final.pdf',
        sizeBytes: 2048,
        declaredExtension: 'pdf',
        headerBytes: const [0x25, 0x50, 0x44, 0x46],
        contentType: 'application/pdf',
        openStream: () => const Stream.empty(),
      );
      final sampleJob = ConversionJob(
        id: 'job-1',
        status: BackendJobStatus.done,
        inputPath: 'in/a.pdf',
        outputPath: 'out/a.txt',
        sourceFormat: 'pdf',
        targetFormat: 'txt',
        originalFilename: 'quarterly_financial_report_2026_final.pdf',
        sizeBytes: 2048,
        createdAt: now,
        expiresAt: now.add(const Duration(hours: 23)),
        downloadUrl: 'https://example.com/a.txt',
      );

      final screens = <Widget>[
        const HomeScreen(),
        ConversionSetupScreen(initialFile: sampleFile),
        ConversionResultScreen(job: sampleJob),
        const ToolsScreen(),
        const CategoryDetailScreen(categoryId: 'pdf'),
        const SettingsScreen(),
      ];

      final configs = [
        (size: const Size(360, 740), scale: 2.0, theme: AppTheme.light()),
        (size: const Size(411, 860), scale: 1.0, theme: AppTheme.dark()),
        (size: const Size(800, 1024), scale: 1.0, theme: AppTheme.light()),
      ];

      for (final screen in screens) {
        for (final cfg in configs) {
          await verifyScreenAtSize(
            tester,
            screen: screen,
            size: cfg.size,
            textScale: cfg.scale,
            theme: cfg.theme,
          );
        }
      }
    },
  );
}
