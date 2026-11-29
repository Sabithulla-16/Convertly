import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/file_picker_service.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/tools/presentation/category_detail_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tool_operation_screen.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFilePicker implements FilePickerService {
  _FakeFilePicker({
    this.multiOutcome = const MultiFilePickCancelled(),
  });

  MultiFilePickOutcome multiOutcome;

  @override
  Future<FilePickOutcome> pickAnyFile() async => const FilePickCancelled();

  @override
  Future<FilePickOutcome> pickPhoto() async => const FilePickCancelled();

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async => multiOutcome;
}

class _FixedFormatsNotifier extends FormatsCatalogNotifier {
  _FixedFormatsNotifier(super._service, FormatsCatalogState fixedState) {
    state = fixedState;
  }

  @override
  Future<void> load({bool forceRefresh = false}) async {}
}

PickedFileInfo _pdfFile(
  String name, {
  int sizeBytes = 1024,
  List<int> header = const [0x25, 0x50, 0x44, 0x46, 0x2D], // %PDF-
}) {
  return PickedFileInfo(
    filename: name,
    sizeBytes: sizeBytes,
    declaredExtension: 'pdf',
    headerBytes: header,
    contentType: 'application/pdf',
    openStream: () => Stream.value(header),
  );
}

void main() {
  const testCatalog = FormatsCatalog(
    totalPairs: 2,
    pairs: [
      FormatPair(source: 'pdf', target: 'pdf', converter: 'pdf_toolkit'),
      FormatPair(source: 'pdf', target: 'zip', converter: 'pdf_toolkit'),
    ],
    bySource: {
      'pdf': ['pdf', 'zip'],
    },
  );

  Future<FormatsService> buildFormatsService() async {
    SharedPreferences.setMockInitialValues({'haptics_enabled': false});
    final prefs = await SharedPreferences.getInstance();
    final service = FormatsService(
      repository: FakeFormatsRepository(catalog: testCatalog),
      prefs: prefs,
    );
    await service.refresh();
    return service;
  }

  Future<void> pumpToolScreen(
    WidgetTester tester, {
    required String operationId,
    required FilePickerService picker,
    List<PickedFileInfo> initialFiles = const [],
    void Function(MultiFileConversionInput)? onLaunched,
  }) async {
    final formatsService = await buildFormatsService();
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/op/$operationId',
      routes: [
        GoRoute(
          path: '/op/:id',
          builder: (_, state) => ToolOperationScreen(
            operationId: state.pathParameters['id']!,
            initialFiles: initialFiles,
          ),
        ),
        GoRoute(
          path: AppRoutes.processing,
          builder: (_, state) {
            final extra = state.extra;
            if (extra is MultiFileConversionInput) {
              onLaunched?.call(extra);
            }
            return const Scaffold(body: Text('ProcessingStub'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          formatsServiceProvider.overrideWithValue(formatsService),
          filePickerServiceProvider.overrideWithValue(picker),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('ToolOperationScreen - Merge PDF (Step 2)', () {
    testWidgets('requires at least 2 files', (tester) async {
      await pumpToolScreen(
        tester,
        operationId: 'merge_pdf',
        picker: _FakeFilePicker(),
        initialFiles: [_pdfFile('a.pdf')],
      );

      expect(find.text('merged.pdf'), findsOneWidget);
      final mergeBtn = find.widgetWithText(FilledButton, 'Merge PDF');
      await tester.ensureVisible(mergeBtn);
      await tester.pumpAndSettle();
      await tester.tap(mergeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Please select at least 2 files.'), findsOneWidget);
    });

    testWidgets('rejects magic-byte mismatch when adding a fake PDF', (
      tester,
    ) async {
      final fakePngAsPdf = _pdfFile(
        'not_a_pdf.pdf',
        header: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
      );
      await pumpToolScreen(
        tester,
        operationId: 'merge_pdf',
        picker: _FakeFilePicker(
          multiOutcome: MultiFilePickSuccess([fakePngAsPdf]),
        ),
      );

      await tester.tap(find.text('Select PDFs'));
      await tester.pumpAndSettle();

      expect(
        find.text('"not_a_pdf.pdf" appears to be PNG, not PDF.'),
        findsOneWidget,
      );
    });

    testWidgets('submits 2 valid PDFs with action=merge', (tester) async {
      MultiFileConversionInput? captured;
      await pumpToolScreen(
        tester,
        operationId: 'merge_pdf',
        picker: _FakeFilePicker(),
        initialFiles: [_pdfFile('first.pdf'), _pdfFile('second.pdf')],
        onLaunched: (input) => captured = input,
      );

      final mergeBtn = find.widgetWithText(FilledButton, 'Merge PDF');
      await tester.ensureVisible(mergeBtn);
      await tester.pumpAndSettle();
      await tester.tap(mergeBtn);
      await tester.pumpAndSettle();

      expect(find.text('ProcessingStub'), findsOneWidget);
      expect(captured, isNotNull);
      expect(captured!.inputs.map((i) => i.filename).toList(), [
        'first.pdf',
        'second.pdf',
      ]);
      expect(captured!.extraOptions['action'], 'merge');
      expect(captured!.displayFilename, 'merged.pdf');
    });
  });

  group('ToolOperationScreen - Split & Extract PDF (Step 3)', () {
    testWidgets('split_pdf validates ranges when Page ranges mode is chosen', (
      tester,
    ) async {
      MultiFileConversionInput? captured;
      await pumpToolScreen(
        tester,
        operationId: 'split_pdf',
        picker: _FakeFilePicker(),
        initialFiles: [_pdfFile('book.pdf')],
        onLaunched: (input) => captured = input,
      );

      await tester.tap(find.text('Page ranges'));
      await tester.pumpAndSettle();

      final splitBtn = find.widgetWithText(FilledButton, 'Split PDF');
      await tester.ensureVisible(splitBtn);
      await tester.pumpAndSettle();
      await tester.tap(splitBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter at least one page or range (e.g. 1-3, 5).'),
        findsWidgets,
      );
      expect(captured, isNull);

      await tester.enterText(find.byType(TextField), '1-3, 4-6');
      await tester.ensureVisible(splitBtn);
      await tester.pumpAndSettle();
      await tester.tap(splitBtn);
      await tester.pumpAndSettle();

      expect(find.text('ProcessingStub'), findsOneWidget);
      expect(captured!.extraOptions['action'], 'split');
      expect(captured!.extraOptions['ranges'], ['1-3', '4-6']);
    });

    testWidgets('extract_pdf requires valid pages and submits action=extract', (
      tester,
    ) async {
      MultiFileConversionInput? captured;
      await pumpToolScreen(
        tester,
        operationId: 'extract_pdf',
        picker: _FakeFilePicker(),
        initialFiles: [_pdfFile('report.pdf')],
        onLaunched: (input) => captured = input,
      );

      await tester.enterText(find.byType(TextField), '1-3, 5');
      final extractBtn = find.widgetWithText(FilledButton, 'Extract Pages');
      await tester.ensureVisible(extractBtn);
      await tester.pumpAndSettle();
      await tester.tap(extractBtn);
      await tester.pumpAndSettle();

      expect(find.text('ProcessingStub'), findsOneWidget);
      expect(captured!.extraOptions['action'], 'extract');
      expect(captured!.extraOptions['pages'], '1-3, 5');
    });
  });

  group('ToolOperationScreen - Rotate PDF (Step 4)', () {
    testWidgets('submits selected angle and optional page range', (
      tester,
    ) async {
      MultiFileConversionInput? captured;
      await pumpToolScreen(
        tester,
        operationId: 'rotate_pdf',
        picker: _FakeFilePicker(),
        initialFiles: [_pdfFile('slides.pdf')],
        onLaunched: (input) => captured = input,
      );

      await tester.tap(find.text('270°'));
      await tester.tap(find.text('Specific pages'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1-2, 4');
      final rotateBtn = find.widgetWithText(FilledButton, 'Rotate PDF');
      await tester.ensureVisible(rotateBtn);
      await tester.pumpAndSettle();
      await tester.tap(rotateBtn);
      await tester.pumpAndSettle();

      expect(find.text('ProcessingStub'), findsOneWidget);
      expect(captured!.extraOptions['action'], 'rotate');
      expect(captured!.extraOptions['angle'], 270);
      expect(captured!.extraOptions['pages'], '1-2, 4');
    });
  });

  group('CategoryDetailScreen PDF Tools', () {
    testWidgets('shows Merge, Split, Extract, and Rotate PDF', (tester) async {
      final formatsService = await buildFormatsService();
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            formatsServiceProvider.overrideWithValue(formatsService),
            formatsCatalogProvider.overrideWith(
              (ref) => _FixedFormatsNotifier(
                formatsService,
                const FormatsLoaded(
                  catalog: testCatalog,
                  isOfflineCache: false,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const CategoryDetailScreen(categoryId: 'pdf'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Merge PDF'), findsOneWidget);
      expect(find.text('Split PDF'), findsOneWidget);
      expect(find.text('Extract Pages'), findsOneWidget);
      expect(find.text('Rotate PDF'), findsOneWidget);
    });
  });
}
