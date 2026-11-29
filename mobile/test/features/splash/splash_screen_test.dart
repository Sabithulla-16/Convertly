import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('SplashScreen renders checking state and Convertly brand', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final formatsService = FormatsService(
      repository: FakeFormatsRepository(),
      prefs: prefs,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          serverStatusProvider.overrideWith(
            (ref) => ServerStatusNotifier(
              healthRepository: FakeHealthRepository(
                onCheck: () async {
                  await Future<void>.delayed(const Duration(seconds: 5));
                  return FakeHealthRepository().checkHealth();
                },
              ),
              formatsService: formatsService,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const SplashScreen(),
        ),
      ),
    );

    expect(find.text('Convertly'), findsOneWidget);
    expect(find.text('Connecting to Convertly...'), findsOneWidget);
  });
}
