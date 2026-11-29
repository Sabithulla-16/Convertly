import 'dart:async';

import 'package:convertly_mobile/app.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Tools -> PDF Tools Category Detail -> tap PDF to TXT opens Conversion Setup',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const catalog = FormatsCatalog(
        totalPairs: 2,
        pairs: [
          FormatPair(source: 'pdf', target: 'txt', converter: 'pdf_tools'),
          FormatPair(source: 'pdf', target: 'zip', converter: 'pdf_tools'),
        ],
        bySource: {
          'pdf': ['txt', 'zip'],
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
            formatsRepositoryProvider.overrideWithValue(
              FakeFormatsRepository(catalog: catalog),
            ),
            serverStatusProvider.overrideWith((ref) {
              final notifier = ServerStatusNotifier(
                healthRepository: ref.watch(healthRepositoryProvider),
                formatsService: ref.watch(formatsServiceProvider),
                listenToConnectivity: false,
              );
              unawaited(notifier.start());
              return notifier;
            }),
          ],
          child: const ConvertlyApp(),
        ),
      );

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tools'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('PDF Tools'));
      await tester.pumpAndSettle();

      expect(find.text('PDF to TXT'), findsOneWidget);
      await tester.tap(find.text('PDF to TXT'));
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Convert to TXT'), findsOneWidget);
    },
  );
}
