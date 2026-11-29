import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/settings/presentation/settings_screen.dart';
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
      FormatPair(source: 'pdf', target: 'txt', converter: 'pdf_tools'),
    ],
    bySource: {
      'png': ['jpg'],
      'pdf': ['txt'],
    },
  );

  Future<SharedPreferences> pumpSettings(
    WidgetTester tester, {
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
          home: const SettingsScreen(),
        ),
      ),
    );
    return prefs;
  }

  testWidgets(
    'SettingsScreen renders preferences, persists theme/haptics, and opens searchable formats in Light & Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final prefs = await pumpSettings(tester, theme: theme);

        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Appearance'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);
        expect(find.text('Maximum File Size'), findsOneWidget);
        expect(find.text('2 pairs'), findsOneWidget);

        // No account/history/subscription settings
        expect(find.text('Account'), findsNothing);
        expect(find.text('Subscription'), findsNothing);
        expect(find.text('History'), findsNothing);

        // Toggle haptics
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(prefs.getBool('settings.haptics_enabled'), isFalse);

        // Change appearance to Dark
        await tester.tap(find.text('Appearance'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dark'));
        await tester.pumpAndSettle();
        expect(prefs.getString('settings.theme_mode'), 'dark');

        // Open Supported Formats and search
        await tester.tap(find.text('Supported Formats'));
        await tester.pumpAndSettle();
        expect(find.text('PNG → JPG'), findsOneWidget);
        expect(find.text('PDF → TXT'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'pdf');
        await tester.pumpAndSettle();
        expect(find.text('PDF → TXT'), findsOneWidget);
        expect(find.text('PNG → JPG'), findsNothing);
      }
    },
  );
}
