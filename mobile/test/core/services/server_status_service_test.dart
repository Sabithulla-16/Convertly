import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'ServerStatusNotifier reaches ready, refreshes formats, and re-checks in foreground',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );

      var healthCalls = 0;
      final notifier = ServerStatusNotifier(
        healthRepository: FakeHealthRepository(
          onCheck: () async {
            healthCalls++;
            return FakeHealthRepository().checkHealth();
          },
        ),
        formatsService: formatsService,
        listenToConnectivity: false,
        readyRecheckInterval: const Duration(milliseconds: 80),
      );

      await notifier.start();
      expect(notifier.state, isA<ServerReady>());
      expect(formatsService.currentCatalog, isNotNull);
      expect(healthCalls, 1);

      // Foreground re-check fires at readyRecheckInterval.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(healthCalls, greaterThanOrEqualTo(2));

      // Pause in background -> stops re-checking.
      notifier.setAppInForeground(inForeground: false);
      final callsWhenPaused = healthCalls;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(healthCalls, callsWhenPaused);

      // Resume in foreground -> resumes re-check schedule.
      notifier.setAppInForeground(inForeground: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(healthCalls, greaterThan(callsWhenPaused));

      notifier.dispose();
    },
  );
}
