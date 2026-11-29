import 'dart:async';

import 'package:convertly_mobile/app.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _IntegrationFilePicker implements FilePickerService {
  @override
  Future<FilePickOutcome> pickAnyFile() async {
    return FilePickSuccess(
      PickedFileInfo(
        filename: 'sample.png',
        sizeBytes: 1024,
        declaredExtension: 'png',
        headerBytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        contentType: 'image/png',
        openStream: () => const Stream.empty(),
      ),
    );
  }

  @override
  Future<FilePickOutcome> pickPhoto() async => const FilePickCancelled();

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => const MultiFilePickCancelled();
}

void main() {
  testWidgets('Splash transitions to Home and selects a valid file to Setup', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    const catalog = FormatsCatalog(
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
          formatsRepositoryProvider.overrideWithValue(
            FakeFormatsRepository(catalog: catalog),
          ),
          filePickerServiceProvider.overrideWithValue(_IntegrationFilePicker()),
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

    // Wait for Splash -> Home transition.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Select Files'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('PNG'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Files'));
    await tester.pumpAndSettle();

    expect(find.text('Convert File'), findsOneWidget);
    expect(find.textContaining('sample.png'), findsOneWidget);
  });
}
