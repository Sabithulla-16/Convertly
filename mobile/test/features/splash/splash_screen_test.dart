import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'SplashScreen shows brand without server status and navigates after short delay without waiting for network',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const SplashScreen(
              minimumDisplayDuration: Duration(milliseconds: 2200),
            ),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('HOME_ROUTE')),
          ),
        ],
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
                    // Simulate a slow 60s server cold start; Splash must NOT wait.
                    await Future<void>.delayed(const Duration(seconds: 60));
                    return FakeHealthRepository().checkHealth();
                  },
                ),
                formatsService: formatsService,
                listenToConnectivity: false,
              ),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );

      expect(find.text('Convertly'), findsOneWidget);
      expect(find.text('Universal File Converter'), findsOneWidget);
      expect(find.text('Connecting to Convertly...'), findsNothing);
      expect(find.text('Waking up the server'), findsNothing);

      // Before 2.2s, still on Splash.
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('HOME_ROUTE'), findsNothing);

      // After 2.2s, navigates to Home even though /health takes 60s.
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();
      expect(find.text('HOME_ROUTE'), findsOneWidget);
    },
  );
}
