import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedServerStatusNotifier extends ServerStatusNotifier {
  _FixedServerStatusNotifier({
    required super.healthRepository,
    required super.formatsService,
    required ServerStatusState initialState,
  }) : super(listenToConnectivity: false) {
    state = initialState;
  }
}

class _FixedFormatsNotifier extends FormatsCatalogNotifier {
  _FixedFormatsNotifier(super._service, FormatsCatalogState fixedState) {
    state = fixedState;
  }

  @override
  Future<void> load({bool forceRefresh = false}) async {}
}

void main() {
  const testCatalog = FormatsCatalog(
    totalPairs: 3,
    pairs: [
      FormatPair(source: 'pdf', target: 'docx', converter: 'pdf2docx'),
      FormatPair(
        source: 'pdf',
        target: 'txt',
        converter: 'pymupdf',
        bestEffort: true,
      ),
      FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
    ],
    bySource: {
      'pdf': ['docx', 'txt'],
      'png': ['jpg'],
    },
  );

  Future<SharedPreferences> pumpSetup(
    WidgetTester tester, {
    PickedFileInfo? file,
    String? preselectedSource,
    String? preselectedTarget,
    ThemeData? theme,
    bool isOffline = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final formatsService = FormatsService(
      repository: FakeFormatsRepository(catalog: testCatalog),
      prefs: prefs,
    );
    await formatsService.refresh();

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          formatsCatalogProvider.overrideWith(
            (ref) => _FixedFormatsNotifier(
              formatsService,
              FormatsLoaded(catalog: testCatalog, isOfflineCache: isOffline),
            ),
          ),
          serverStatusProvider.overrideWith(
            (ref) => _FixedServerStatusNotifier(
              healthRepository: FakeHealthRepository(),
              formatsService: formatsService,
              initialState: isOffline
                  ? const ServerOffline()
                  : const ServerChecking(),
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: ConversionSetupScreen(
            initialFile: file,
            preselectedSource: preselectedSource,
            preselectedTarget: preselectedTarget,
          ),
        ),
      ),
    );
    return prefs;
  }

  testWidgets(
    'ConversionSetupScreen renders file card, output buttons, and best-effort banner in Light & Dark',
    (tester) async {
      final file = PickedFileInfo(
        filename: 'quarterly_financial_report_2026_final.pdf',
        sizeBytes: 2400 * 1024,
        declaredExtension: 'pdf',
        headerBytes: const [0x25, 0x50, 0x44, 0x46],
        contentType: 'application/pdf',
        openStream: () => const Stream.empty(),
      );

      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final prefs = await pumpSetup(tester, file: file, theme: theme);

        expect(find.text('Step 2 of 3'), findsOneWidget);
        expect(find.textContaining('.pdf'), findsWidgets);
        if (AppConfig.serverToolsEnabled) {
          expect(find.text('DOCX'), findsWidgets);
          expect(find.text('TXT'), findsOneWidget);
          expect(find.text('Convert to DOCX'), findsOneWidget);
          expect(find.textContaining('Best-effort conversion'), findsNothing);

          // Select TXT (which has bestEffort: true)
          await tester.tap(find.text('TXT'));
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView), const Offset(0, -300));
          await tester.pumpAndSettle();

          expect(find.text('Convert to TXT'), findsOneWidget);
          expect(find.textContaining('Best-effort conversion'), findsOneWidget);
          expect(prefs.getString('settings.last_target.pdf'), 'txt');
        } else {
          expect(find.text('DOCX'), findsNothing);
          expect(find.text('JPG'), findsWidgets);
          expect(find.text('TXT'), findsWidgets);
          await tester.tap(find.text('TXT'));
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView), const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(find.text('Convert to TXT'), findsOneWidget);
          expect(prefs.getString('settings.last_target.pdf'), 'txt');
        }
      }
    },
  );

  testWidgets(
    'ConversionSetupScreen handles preselected route params and falls back safely in local-only mode',
    (tester) async {
      await pumpSetup(
        tester,
        preselectedSource: 'pdf',
        preselectedTarget: 'docx',
        isOffline: true,
      );

      expect(find.text('No file selected'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      if (AppConfig.serverToolsEnabled) {
        expect(find.text('Convert to DOCX'), findsOneWidget);
        expect(
          find.text('This conversion needs an internet connection.'),
          findsOneWidget,
        );
      } else {
        expect(find.text('Convert to DOCX'), findsNothing);
        expect(
          find.text('This conversion needs an internet connection.'),
          findsNothing,
        );
      }
    },
  );
}
