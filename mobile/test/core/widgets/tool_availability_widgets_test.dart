import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestServerNotifier extends ServerStatusNotifier {
  _TestServerNotifier({
    required super.healthRepository,
    required super.formatsService,
    required ServerStatusState initial,
  }) : super(listenToConnectivity: false) {
    state = initial;
  }

  // ignore: use_setters_to_change_properties, test helper method
  void setTestState(ServerStatusState next) {
    state = next;
  }
}

void main() {
  testWidgets(
    'ToolAvailabilityCard shows Needs internet when locked, opens bottom sheet on tap, and unlocks live',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );
      final serverNotifier = _TestServerNotifier(
        healthRepository: FakeHealthRepository(),
        formatsService: formatsService,
        initial: const ServerOffline(),
      );

      var tappedWhenAvailable = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            serverStatusProvider.overrideWith((_) => serverNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final serverState = ref.watch(serverStatusProvider);
                  final availability = ToolAvailability.compute(
                    executionClass: ToolExecutionClass.serverOnly,
                    serverStatus: serverState,
                  );
                  return ToolAvailabilityCard(
                    toolName: 'Office Converter',
                    availability: availability,
                    onTap: () => tappedWhenAvailable = true,
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Office Converter'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Locked state visible with semantics.
      expect(find.text('Needs internet'), findsOneWidget);
      final semanticsFinder = find.bySemanticsLabel(
        'Office Converter, needs internet, unavailable',
      );
      expect(semanticsFinder, findsOneWidget);

      // Tapping locked card opens bottom sheet, does not trigger onTap.
      await tester.tap(find.byType(ToolAvailabilityCard));
      await tester.pumpAndSettle();

      expect(tappedWhenAvailable, isFalse);
      expect(
        find.text(
          "This conversion runs on our server and needs an internet connection. It will unlock automatically when you're online.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Server becomes ready -> card unlocks automatically and live.
      serverNotifier.setTestState(
        const ServerReady(
          health: HealthStatus(
            status: 'ok',
            appName: 'Convertly',
            version: '1.0.0',
            environment: 'test',
            maxFileSizeMb: 50,
            fileTtlHours: 24,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Needs internet'), findsNothing);
      await tester.tap(find.byType(ToolAvailabilityCard));
      await tester.pumpAndSettle();
      expect(tappedWhenAvailable, isTrue);
    },
  );
}
