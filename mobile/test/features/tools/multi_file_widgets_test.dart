import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/multi_file_picker.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/options_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'MultiFilePicker supports reorder buttons, remove, and duplicate warning',
    (tester) async {
      final files = [
        PickedFileInfo(
          filename: 'first.pdf',
          sizeBytes: 1024,
          declaredExtension: 'pdf',
          headerBytes: const [],
          contentType: 'application/pdf',
          openStream: () => const Stream.empty(),
        ),
        PickedFileInfo(
          filename: 'first.pdf',
          sizeBytes: 2048,
          declaredExtension: 'pdf',
          headerBytes: const [],
          contentType: 'application/pdf',
          openStream: () => const Stream.empty(),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return SingleChildScrollView(
                  child: MultiFilePicker(
                    files: files,
                    maxTotalBytes: 50 * 1024 * 1024,
                    maxFiles: 20,
                    onAddFiles: () {},
                    onRemoveAt: (i) => setState(() => files.removeAt(i)),
                    onReorder: (oldIndex, newIndex) {
                      setState(() {
                        var target = newIndex;
                        if (target > oldIndex) target--;
                        final item = files.removeAt(oldIndex);
                        files.insert(target, item);
                      });
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );

      expect(
        find.textContaining('Duplicate file name detected'),
        findsOneWidget,
      );
      expect(find.text('2 / 20 files'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove first.pdf').first);
      await tester.pumpAndSettle();
      expect(find.text('1 / 20 files'), findsOneWidget);
      expect(find.textContaining('Duplicate file name detected'), findsNothing);
    },
  );

  testWidgets(
    'OptionsPanel renders password visibility toggle and choice chips',
    (tester) async {
      var values = <String, dynamic>{};
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return OptionsPanel(
                  fields: [
                    ...ToolOperationsCatalog.byId('rotate_pdf')!.optionsSchema,
                    ...ToolOperationsCatalog.byId('protect_pdf')!.optionsSchema,
                  ],
                  values: values,
                  onChanged: (next) => setState(() => values = next),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('90°'), findsOneWidget);
      expect(find.text('180°'), findsOneWidget);
      expect(find.text('270°'), findsOneWidget);

      await tester.tap(find.text('180°'));
      await tester.pumpAndSettle();
      expect(values['angle'], 180);

      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide password'), findsOneWidget);
    },
  );

  test(
    'ToolOperationsCatalog filters operations by backend /formats support',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = FormatsService(
        repository: FakeFormatsRepository(
          catalog: const FormatsCatalog(
            totalPairs: 2,
            pairs: [
              FormatPair(
                source: 'pdf',
                target: 'pdf',
                converter: 'pdf_toolkit',
              ),
              FormatPair(
                source: 'pdf',
                target: 'zip',
                converter: 'pdf_toolkit',
              ),
            ],
            bySource: {
              'pdf': ['pdf', 'zip'],
            },
          ),
        ),
        prefs: prefs,
      );
      await service.refresh();

      final pdfOps = ToolOperationsCatalog.supportedForCategory(
        FormatCategory.pdf,
        service,
      );
      expect(pdfOps.any((op) => op.id == 'merge_pdf'), isTrue);
      expect(pdfOps.any((op) => op.id == 'split_pdf'), isTrue);
      expect(
        pdfOps.any((op) => op.id == 'pdf_to_jpg'),
        !AppConfig.serverToolsEnabled,
      );
      if (!AppConfig.serverToolsEnabled) {
        expect(pdfOps.any((op) => op.id == 'compress_pdf'), isFalse);
      }
    },
  );
}
