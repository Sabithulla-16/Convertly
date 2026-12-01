import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/presentation/widgets/skeleton_box.dart';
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
  const testCatalog = FormatsCatalog(
    totalPairs: 2,
    pairs: [
      FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
      FormatPair(source: 'pdf', target: 'docx', converter: 'pdf2docx'),
    ],
    bySource: {
      'png': ['jpg'],
      'pdf': ['docx'],
    },
  );

  Future<void> pumpTools(
    WidgetTester tester, {
    required FormatsCatalogState formatsState,
    ThemeData? theme,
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
            (ref) => _FixedFormatsNotifier(formatsService, formatsState),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: const ToolsScreen(),
        ),
      ),
    );
  }

  testWidgets(
    'ToolsScreen renders popular pairs from /formats, categories, and search in Light & Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await pumpTools(
          tester,
          theme: theme,
          formatsState: const FormatsLoaded(
            catalog: testCatalog,
            isOfflineCache: false,
          ),
        );

        expect(find.text('Explore Tools'), findsOneWidget);
        expect(find.text('PNG → JPG'), findsOneWidget);
        if (AppConfig.serverToolsEnabled) {
          expect(find.text('PDF → DOCX'), findsOneWidget);
          // Not in testCatalog -> must be hidden
          expect(find.text('CSV → XLSX'), findsNothing);
        } else {
          expect(find.text('PDF → DOCX'), findsNothing);
        }

        expect(find.text('PDF Tools'), findsOneWidget);
        expect(find.text('Image Converter'), findsOneWidget);

        // Search filtering & empty state
        await tester.enterText(find.byType(TextField), 'zzzz');
        await tester.pumpAndSettle();
        expect(find.text('No matching tools or formats'), findsOneWidget);

        await tester.tap(find.text('Clear search'));
        await tester.pumpAndSettle();
        expect(find.text('PNG → JPG'), findsOneWidget);
      }
    },
  );

  testWidgets('ToolsScreen shows skeletons, offline note, and error retry', (
    tester,
  ) async {
    await pumpTools(tester, formatsState: const FormatsLoading());
    expect(find.byType(SkeletonBox), findsWidgets);

    await pumpTools(
      tester,
      formatsState: const FormatsLoaded(
        catalog: testCatalog,
        isOfflineCache: true,
      ),
    );
    expect(
      find.text('Offline • Showing cached formats'),
      AppConfig.serverToolsEnabled ? findsOneWidget : findsNothing,
    );

    await pumpTools(tester, formatsState: const FormatsError(NetworkError()));
    expect(find.text("We couldn't reach the server."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
