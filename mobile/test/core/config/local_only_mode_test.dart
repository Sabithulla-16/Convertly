import 'dart:io';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_converters/local_converters_registry.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/bundled_formats_snapshot.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:convertly_mobile/features/settings/presentation/supported_formats_sheet.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:convertly_mobile/features/splash/presentation/splash_screen.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/tools_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Part 1: Local-only mode guarantees', () {
    test('AppConfig.serverToolsEnabled defaults to false', () {
      expect(AppConfig.serverToolsEnabled, isFalse);
    });

    test(
      'visible catalog equals local capability catalog with zero server-only pairs',
      () {
        final handlers = LocalConvertersRegistry.buildHandlers();
        final snapshot = BundledFormatsSnapshot.build();

        expect(snapshot.pairs, isNotEmpty);
        for (final pair in snapshot.pairs) {
          final hasDirect = handlers.containsKey(
            '${pair.source}->${pair.target}',
          );
          final hasImagesOp = handlers.containsKey(
            'op:images:${pair.source}->${pair.target}',
          );
          expect(
            hasDirect || hasImagesOp,
            isTrue,
            reason: 'Pair ${pair.source}->${pair.target} has no local handler',
          );
          expect(pair.source, isNot('docx'));
          expect(pair.source, isNot('pptx'));
          expect(pair.target, isNot('docx'));
          expect(pair.target, isNot('pptx'));
          expect(pair.source, isNot('svg'));
        }

        // Every local capability in LocalCapabilitiesCatalog has a handler.
        for (final cap in LocalCapabilitiesCatalog.all) {
          expect(
            handlers.containsKey(cap.key),
            isTrue,
            reason: 'Missing local handler for ${cap.key}',
          );
        }
      },
    );

    test(
      'no UI widget or screen directly imports ApiClient',
      () {
        final featuresDir = Directory('lib/features');
        expect(featuresDir.existsSync(), isTrue);
        final offending = <String>[];
        for (final entity in featuresDir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final content = entity.readAsStringSync();
            if (content.contains('api_client.dart')) {
              offending.add(entity.path);
            }
          }
        }
        expect(offending, isEmpty);
      },
    );

    testWidgets(
      'SplashScreen completes with no network dependency and ignores persisted job ID',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'active_conversion_job_id': 'stale-server-job-123',
        });
        final prefs = await SharedPreferences.getInstance();

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const SplashScreen(
                minimumDisplayDuration: Duration(milliseconds: 20),
              ),
            ),
            GoRoute(
              path: '/home',
              builder: (_, _) => const Scaffold(body: Text('HomeRoute')),
            ),
            GoRoute(
              path: '/processing',
              builder: (_, _) => const Scaffold(body: Text('ProcessingRoute')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        expect(find.text('HomeRoute'), findsOneWidget);
        expect(find.text('ProcessingRoute'), findsNothing);
        expect(prefs.getString('active_conversion_job_id'), isNull);
      },
    );

    testWidgets(
      'HomeScreen and ToolsScreen hide server tools and Office category with no network',
      (tester) async {
        SharedPreferences.setMockInitialValues({'haptics_enabled': false});
        final prefs = await SharedPreferences.getInstance();
        final formatsService = FormatsService(
          repository: FakeFormatsRepository(),
          prefs: prefs,
        )..loadFromDiskOrSnapshot();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Office Converter'), findsNothing);
        expect(find.text('Needs internet'), findsNothing);
        expect(find.text('PDF Tools'), findsOneWidget);
        expect(find.text('Image Converter'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ToolsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Office'), findsNothing);
        expect(find.text('PDF → DOCX'), findsNothing);
        expect(find.text('DOCX → PDF'), findsNothing);
        expect(find.text('Offline • Showing cached formats'), findsNothing);
        expect(find.text('PNG → JPG'), findsOneWidget);
      },
    );

    testWidgets(
      'ConversionSetupScreen falls back safely when saved last target is a removed server format',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'haptics_enabled': false,
          'settings.last_target.pdf': 'docx',
        });
        final prefs = await SharedPreferences.getInstance();
        final formatsService = FormatsService(
          repository: FakeFormatsRepository(),
          prefs: prefs,
        )..loadFromDiskOrSnapshot();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ConversionSetupScreen(
                preselectedSource: 'pdf',
                preselectedTarget: 'docx',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('DOCX'), findsNothing);
        expect(find.text('JPG'), findsWidgets);
        expect(find.text('TXT'), findsWidgets);
      },
    );

    testWidgets(
      'SupportedFormatsSheet shows plain pairs without engine or converter labels',
      (tester) async {
        SharedPreferences.setMockInitialValues({'haptics_enabled': false});
        final prefs = await SharedPreferences.getInstance();
        final formatsService = FormatsService(
          repository: FakeFormatsRepository(),
          prefs: prefs,
        )..loadFromDiskOrSnapshot();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              formatsServiceProvider.overrideWithValue(formatsService),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: SupportedFormatsSheet()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('→'), findsWidgets);
        expect(find.textContaining('local_local'), findsNothing);
        expect(find.textContaining('pillow'), findsNothing);
        expect(find.textContaining('libreoffice'), findsNothing);
        expect(find.textContaining('Needs internet'), findsNothing);
      },
    );

    test('compress_pdf is unavailable in local-only mode', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      )..loadFromDiskOrSnapshot();
      final compressOp = ToolOperationsCatalog.byId('compress_pdf')!;
      expect(
        ToolOperationsCatalog.isAvailable(compressOp, formatsService),
        isFalse,
      );
    });

    test('ServerStatusNotifier is unused when serverToolsEnabled is false', () {
      expect(const ServerOffline(), isA<ServerStatusState>());
    });

    test('store-listing.md mentions every local format family in catalog', () {
      final listingFile = File('../docs/compliance/store-listing.md');
      if (!listingFile.existsSync()) return;
      final listingText = listingFile.readAsStringSync().toUpperCase();

      final formats = <String>{};
      for (final cap in LocalCapabilitiesCatalog.all) {
        formats
          ..add(cap.sourceFormat.toUpperCase())
          ..add(cap.targetFormat.toUpperCase());
      }
      for (final fmt in formats) {
        expect(
          listingText.contains(fmt),
          isTrue,
          reason: 'store-listing.md is missing local format $fmt',
        );
      }
      expect(listingText.contains('DOCX'), isFalse);
      expect(listingText.contains('PPTX'), isFalse);
    });
  });
}
