import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFilePickerService implements FilePickerService {
  _FakeFilePickerService({
    this.anyFileOutcome = const FilePickCancelled(),
    this.photoOutcome = const FilePickCancelled(),
  });

  FilePickOutcome anyFileOutcome;
  FilePickOutcome photoOutcome;

  @override
  Future<FilePickOutcome> pickAnyFile() async => anyFileOutcome;

  @override
  Future<FilePickOutcome> pickPhoto() async => photoOutcome;

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => const MultiFilePickCancelled();
}

class _FixedFormatsNotifier extends FormatsCatalogNotifier {
  _FixedFormatsNotifier(super._service, FormatsCatalogState fixedState) {
    state = fixedState;
  }

  @override
  Future<void> load({bool forceRefresh = false}) async {}
}

void main() {
  const testCatalog = FormatsCatalog(
    totalPairs: 3,
    pairs: [
      FormatPair(source: 'pdf', target: 'docx', converter: 'pdf2docx'),
      FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
      FormatPair(source: 'pptx', target: 'pdf', converter: 'libreoffice'),
    ],
    bySource: {
      'pdf': ['docx'],
      'png': ['jpg'],
      'pptx': ['pdf'],
    },
  );

  Future<void> pumpHome(
    WidgetTester tester, {
    required FormatsCatalogState formatsState,
    FilePickerService? picker,
    ThemeData? theme,
    bool initialOffline = false,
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
            (ref) => _FixedFormatsNotifier(formatsService, formatsState),
          ),
          filePickerServiceProvider.overrideWithValue(
            picker ?? _FakeFilePickerService(),
          ),
          serverStatusProvider.overrideWith(
            (ref) => ServerStatusNotifier(
              healthRepository: FakeHealthRepository(),
              formatsService: formatsService,
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          home: HomeScreen(initialOffline: initialOffline),
        ),
      ),
    );
  }

  testWidgets(
    'HomeScreen renders dynamic formats and max size in Light and Dark',
    (tester) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        await pumpHome(
          tester,
          theme: theme,
          formatsState: const FormatsLoaded(
            catalog: testCatalog,
            isOfflineCache: false,
          ),
        );

        expect(find.text('Convertly'), findsOneWidget);
        expect(find.text('Select Files'), findsOneWidget);
        expect(find.text('Browse Files'), findsOneWidget);
        expect(find.text('Photos'), findsOneWidget);
        expect(find.text('Maximum file size: 50 MB'), findsOneWidget);
        expect(find.text('PDF Tools'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(find.text('PDF'), findsOneWidget);
        expect(find.text('PNG'), findsOneWidget);
        expect(find.text('PPTX'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'HomeScreen omits offline error banner and shows formats error retry',
    (
      tester,
    ) async {
      await pumpHome(
        tester,
        formatsState: const FormatsLoaded(
          catalog: testCatalog,
          isOfflineCache: true,
        ),
      );
      expect(find.textContaining('Offline mode'), findsNothing);

      await pumpHome(
        tester,
        formatsState: const FormatsError(NetworkError()),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text("We couldn't reach the server."), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen shows magic-byte mismatch warning and permission denial',
    (tester) async {
      final picker = _FakeFilePickerService(
        anyFileOutcome: FilePickSuccess(
          PickedFileInfo(
            filename: 'misnamed.png',
            sizeBytes: 2048,
            declaredExtension: 'png',
            headerBytes: const [0x25, 0x50, 0x44, 0x46, 0x2D],
            contentType: 'image/png',
            openStream: () => const Stream.empty(),
          ),
        ),
        photoOutcome: const FilePickPermissionDenied(sourceName: 'Photos'),
      );

      await pumpHome(
        tester,
        picker: picker,
        formatsState: const FormatsLoaded(
          catalog: testCatalog,
          isOfflineCache: false,
        ),
      );

      await tester.tap(find.text('Select Files'));
      await tester.pumpAndSettle();

      expect(find.text('File content mismatch'), findsOneWidget);
      expect(find.text('Use .pdf instead'), findsOneWidget);

      await tester.tap(find.text('Photos'));
      await tester.pumpAndSettle();

      expect(find.text('Permission needed'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);
    },
  );
}
