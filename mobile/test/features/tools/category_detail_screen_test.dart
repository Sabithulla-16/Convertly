import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/tools/presentation/category_detail_screen.dart';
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
    totalPairs: 4,
    pairs: [
      FormatPair(source: 'pdf', target: 'pdf', converter: 'pdf_tools'),
      FormatPair(source: 'pdf', target: 'txt', converter: 'pdf_tools'),
      FormatPair(source: 'pdf', target: 'zip', converter: 'pdf_tools'),
      FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
    ],
    bySource: {
      'pdf': ['pdf', 'txt', 'zip'],
      'png': ['jpg'],
    },
  );

  Future<void> pumpCategory(
    WidgetTester tester, {
    required String categoryId,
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
            (ref) => _FixedFormatsNotifier(
              formatsService,
              const FormatsLoaded(catalog: testCatalog, isOfflineCache: false),
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: CategoryDetailScreen(categoryId: categoryId),
        ),
      ),
    );
  }

  testWidgets(
    'CategoryDetailScreen shows supported PDF operations and pairs in Light & Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await pumpCategory(tester, categoryId: 'pdf', theme: theme);

        expect(find.text('PDF Tools'), findsWidgets);
        expect(find.text('PDF to TXT'), findsOneWidget);
        expect(find.text('PDF to ZIP'), findsOneWidget);

        // Steps 2-7 PDF operations are shown when backend supports pdf->pdf / pdf->zip
        expect(find.text('Merge PDF'), findsOneWidget);
        expect(find.text('Split PDF'), findsOneWidget);
        expect(find.text('Extract Pages'), findsOneWidget);
        expect(find.text('Rotate PDF'), findsOneWidget);
        expect(
          find.text('Compress PDF'),
          AppConfig.serverToolsEnabled ? findsOneWidget : findsNothing,
        );
        expect(find.text('Protect PDF'), findsOneWidget);
        expect(find.text('Unlock PDF'), findsOneWidget);

        // Unsupported pairs must NOT appear
        expect(find.text('PDF to DOCX'), findsNothing);

        // Search within category
        await tester.enterText(find.byType(TextField), 'zip');
        await tester.pumpAndSettle();
        expect(find.text('PDF to ZIP'), findsOneWidget);
        expect(find.text('PDF to TXT'), findsNothing);

        await tester.enterText(find.byType(TextField), 'nope');
        await tester.pumpAndSettle();
        expect(find.text('No matching conversions'), findsOneWidget);
        await tester.tap(find.text('Clear search'));
        await tester.pumpAndSettle();
        expect(find.text('PDF to TXT'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'CategoryDetailScreen shows empty state when category has no pairs',
    (tester) async {
      await pumpCategory(
        tester,
        categoryId: AppConfig.serverToolsEnabled ? 'text' : 'office',
      );
      expect(
        find.text('No conversions available in this category yet.'),
        findsOneWidget,
      );
    },
  );
}
