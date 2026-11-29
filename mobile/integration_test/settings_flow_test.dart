import 'dart:async';

import 'package:convertly_mobile/app.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Settings tab -> change theme to Dark and open Privacy in-app page',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const catalog = FormatsCatalog(
        totalPairs: 1,
        pairs: [FormatPair(source: 'png', target: 'jpg', converter: 'pillow')],
        bySource: {
          'png': ['jpg'],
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

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(prefs.getString('settings.theme_mode'), 'dark');

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privacy'));
      await tester.pumpAndSettle();

      expect(find.text('Automatic 24-hour deletion'), findsOneWidget);
    },
  );
}
