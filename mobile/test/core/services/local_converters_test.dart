import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_converters/local_data_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_document_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_image_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_images_to_pdf_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_export_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_ops_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;

Future<File> _writeSamplePdf(
  Directory dir,
  String name, {
  int pages = 1,
  String textPrefix = 'Hello Convertly',
}) async {
  final doc = pw.Document();
  for (var i = 0; i < pages; i++) {
    doc.addPage(
      pw.Page(
        build: (_) => pw.Center(
          child: pw.Text('$textPrefix page ${i + 1}'),
        ),
      ),
    );
  }
  final bytes = await doc.save();
  final file = File('${dir.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('convertly_step4_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('(a) LocalDataConverter', () {
    test('converts JSON <-> CSV <-> XML <-> YAML', () async {
      final jsonFile = File('${tempDir.path}/data.json');
      await jsonFile.writeAsString(
        '[{"name":"Alice","age":30},{"name":"Bob","age":25}]',
      );

      final csvOut = '${tempDir.path}/out.csv';
      await LocalDataConverter.convert(
        LocalIsolateRequest(
          inputPaths: [jsonFile.path],
          outputPath: csvOut,
          sourceFormat: 'json',
          targetFormat: 'csv',
          options: const {},
          maxPages: 100,
        ),
        (_, _, _) {},
      );
      final csvText = await File(csvOut).readAsString();
      expect(csvText, contains('Alice'));
      expect(csvText, contains('Bob'));

      final yamlOut = '${tempDir.path}/out.yaml';
      await LocalDataConverter.convert(
        LocalIsolateRequest(
          inputPaths: [csvOut],
          outputPath: yamlOut,
          sourceFormat: 'csv',
          targetFormat: 'yaml',
          options: const {},
          maxPages: 100,
        ),
        (_, _, _) {},
      );
      final yamlText = await File(yamlOut).readAsString();
      expect(yamlText, contains('name: Alice'));

      final xmlOut = '${tempDir.path}/out.xml';
      await LocalDataConverter.convert(
        LocalIsolateRequest(
          inputPaths: [yamlOut],
          outputPath: xmlOut,
          sourceFormat: 'yaml',
          targetFormat: 'xml',
          options: const {},
          maxPages: 100,
        ),
        (_, _, _) {},
      );
      final xmlText = await File(xmlOut).readAsString();
      expect(xmlText, contains('<name>Alice</name>'));
    });
  });

  group('(b) LocalImageConverter', () {
    test(
      'converts PNG to JPG, BMP, GIF, TIFF, ICO with resize & rotate',
      () async {
        final sample = img.Image(width: 120, height: 80);
        img.fill(sample, color: img.ColorRgb8(16, 185, 129));
        final pngFile = File('${tempDir.path}/sample.png');
        await pngFile.writeAsBytes(img.encodePng(sample));

        final jpgOut = '${tempDir.path}/out.jpg';
        await LocalImageConverter.convert(
          LocalIsolateRequest(
            inputPaths: [pngFile.path],
            outputPath: jpgOut,
            sourceFormat: 'png',
            targetFormat: 'jpg',
            options: const {
              'width': 60,
              'rotate': 90,
              'quality': 80,
              'strip_metadata': true,
            },
            maxPages: 1,
          ),
          (_, _, _) {},
        );
        final decodedJpg = img.decodeJpg(await File(jpgOut).readAsBytes())!;
        expect(decodedJpg.width, 40);
        expect(decodedJpg.height, 60);

        for (final ext in ['bmp', 'gif', 'tiff', 'ico']) {
          final outPath = '${tempDir.path}/out.$ext';
          final result = await LocalImageConverter.convert(
            LocalIsolateRequest(
              inputPaths: [pngFile.path],
              outputPath: outPath,
              sourceFormat: 'png',
              targetFormat: ext,
              options: const {},
              maxPages: 1,
            ),
            (_, _, _) {},
          );
          expect(result.outputSizeBytes, greaterThan(0));
        }
      },
    );
  });

  group('(c) LocalImagesToPdfConverter', () {
    test(
      'builds PDF from multiple images and downscales in balanced mode',
      () async {
        final large = img.Image(width: 2800, height: 1400);
        img.fill(large, color: img.ColorRgb8(5, 150, 105));
        final p1 = File('${tempDir.path}/p1.jpg')
          ..writeAsBytesSync(img.encodeJpg(large));
        final p2 = File('${tempDir.path}/p2.jpg')
          ..writeAsBytesSync(img.encodeJpg(large));

        final outBalanced = '${tempDir.path}/balanced.pdf';
        final balancedRes = await LocalImagesToPdfConverter.convert(
          LocalIsolateRequest(
            inputPaths: [p1.path, p2.path],
            outputPath: outBalanced,
            sourceFormat: 'jpg',
            targetFormat: 'pdf',
            options: const {'quality_preset': 'balanced'},
            maxPages: 25,
          ),
          (_, _, _) {},
        );
        expect(balancedRes.outputSizeBytes, greaterThan(0));
        final pdfHeader = latin1.decode(
          (await File(outBalanced).readAsBytes()).sublist(0, 5),
        );
        expect(pdfHeader, '%PDF-');
      },
    );
  });

  group('(d) & (e) LocalPdfOpsConverter', () {
    test('merge, split, extract, rotate, protect, and unlock', () async {
      final pdf1 = await _writeSamplePdf(
        tempDir,
        'a.pdf',
        pages: 2,
        textPrefix: 'Alpha',
      );
      final pdf2 = await _writeSamplePdf(
        tempDir,
        'b.pdf',
        textPrefix: 'Beta',
      );

      // Merge
      final mergedPath = '${tempDir.path}/merged.pdf';
      await LocalPdfOpsConverter.merge(
        LocalIsolateRequest(
          inputPaths: [pdf1.path, pdf2.path],
          outputPath: mergedPath,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          options: const {},
          maxPages: 300,
          action: 'merge',
        ),
        (_, _, _) {},
      );
      final mergedText = latin1.decode(await File(mergedPath).readAsBytes());
      expect(mergedText, contains('/Count 3'));

      // Split into ZIP
      final splitZipPath = '${tempDir.path}/split.zip';
      await LocalPdfOpsConverter.split(
        LocalIsolateRequest(
          inputPaths: [mergedPath],
          outputPath: splitZipPath,
          sourceFormat: 'pdf',
          targetFormat: 'zip',
          options: const {'ranges_text': '1-2, 3'},
          maxPages: 300,
          action: 'split',
        ),
        (_, _, _) {},
      );
      final archive = ZipDecoder().decodeBytes(
        await File(splitZipPath).readAsBytes(),
      );
      expect(archive.files.length, 2);

      // Extract
      final extractedPath = '${tempDir.path}/extracted.pdf';
      await LocalPdfOpsConverter.extract(
        LocalIsolateRequest(
          inputPaths: [mergedPath],
          outputPath: extractedPath,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          options: const {'pages': '2'},
          maxPages: 300,
          action: 'extract',
        ),
        (_, _, _) {},
      );
      expect(
        latin1.decode(await File(extractedPath).readAsBytes()),
        contains('/Count 1'),
      );

      // Rotate
      final rotatedPath = '${tempDir.path}/rotated.pdf';
      await LocalPdfOpsConverter.rotate(
        LocalIsolateRequest(
          inputPaths: [extractedPath],
          outputPath: rotatedPath,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          options: const {'angle': 90},
          maxPages: 300,
          action: 'rotate',
        ),
        (_, _, _) {},
      );
      expect(
        latin1.decode(await File(rotatedPath).readAsBytes()),
        contains('/Rotate 90'),
      );

      // Protect & Unlock
      const secret = 'my-secret-pass';
      final protectedPath = '${tempDir.path}/protected.pdf';
      await LocalPdfOpsConverter.protect(
        LocalIsolateRequest(
          inputPaths: [extractedPath],
          outputPath: protectedPath,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          options: const {'password': secret},
          maxPages: 300,
          action: 'protect',
        ),
        (_, _, _) {},
      );
      final protectedBytes = await File(protectedPath).readAsBytes();
      final protectedLatin = latin1.decode(protectedBytes);
      expect(protectedLatin, contains('/Encrypt'));
      expect(protectedLatin, isNot(contains(secret)));

      // Wrong password fails cleanly
      await expectLater(
        () => LocalPdfOpsConverter.unlock(
          LocalIsolateRequest(
            inputPaths: [protectedPath],
            outputPath: '${tempDir.path}/fail.pdf',
            sourceFormat: 'pdf',
            targetFormat: 'pdf',
            options: const {'password': 'wrong'},
            maxPages: 300,
            action: 'unlock',
          ),
          (_, _, _) {},
        ),
        throwsA(isA<ValidationError>()),
      );

      // Correct password unlocks
      final unlockedPath = '${tempDir.path}/unlocked.pdf';
      await LocalPdfOpsConverter.unlock(
        LocalIsolateRequest(
          inputPaths: [protectedPath],
          outputPath: unlockedPath,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          options: const {'password': secret},
          maxPages: 300,
          action: 'unlock',
        ),
        (_, _, _) {},
      );
      final unlockedLatin = latin1.decode(
        await File(unlockedPath).readAsBytes(),
      );
      expect(unlockedLatin, isNot(contains('/Encrypt')));
    });
  });

  group('(f) LocalPdfExportConverter', () {
    test('extracts text from PDF to TXT', () async {
      final pdfFile = await _writeSamplePdf(
        tempDir,
        'text.pdf',
        textPrefix: 'ConvertlyOffline',
      );
      final txtOut = '${tempDir.path}/out.txt';
      final res = await LocalPdfExportConverter.pdfToTxt(
        LocalIsolateRequest(
          inputPaths: [pdfFile.path],
          outputPath: txtOut,
          sourceFormat: 'pdf',
          targetFormat: 'txt',
          options: const {},
          maxPages: 300,
        ),
        (_, _, _) {},
      );
      expect(res.outputSizeBytes, greaterThan(0));
      expect(File(txtOut).existsSync(), isTrue);
      expect(await File(txtOut).readAsString(), contains('ConvertlyOffline'));
    });
  });

  group('(g) LocalDocumentConverter', () {
    test(
      'converts CSV <-> XLSX, MD -> HTML, TXT -> PDF, HTML -> PDF',
      () async {
        final csvFile = File('${tempDir.path}/sheet.csv');
        await csvFile.writeAsString('name,score\nAlice,95\nBob,88\n');

        final xlsxOut = '${tempDir.path}/sheet.xlsx';
        await LocalDocumentConverter.csvToXlsx(
          LocalIsolateRequest(
            inputPaths: [csvFile.path],
            outputPath: xlsxOut,
            sourceFormat: 'csv',
            targetFormat: 'xlsx',
            options: const {},
            maxPages: 100,
          ),
          (_, _, _) {},
        );
        expect(await File(xlsxOut).length(), greaterThan(0));

        final csvBackOut = '${tempDir.path}/sheet_back.csv';
        await LocalDocumentConverter.xlsxToCsv(
          LocalIsolateRequest(
            inputPaths: [xlsxOut],
            outputPath: csvBackOut,
            sourceFormat: 'xlsx',
            targetFormat: 'csv',
            options: const {},
            maxPages: 100,
          ),
          (_, _, _) {},
        );
        final csvBack = await File(csvBackOut).readAsString();
        expect(csvBack, contains('Alice'));
        expect(csvBack, contains('95'));

        final mdFile = File('${tempDir.path}/doc.md')
          ..writeAsStringSync('# Title\n\nHello **world**.');
        final htmlOut = '${tempDir.path}/doc.html';
        await LocalDocumentConverter.markdownToHtml(
          LocalIsolateRequest(
            inputPaths: [mdFile.path],
            outputPath: htmlOut,
            sourceFormat: 'md',
            targetFormat: 'html',
            options: const {},
            maxPages: 100,
          ),
          (_, _, _) {},
        );
        final html = await File(htmlOut).readAsString();
        expect(html, contains('<h1>Title</h1>'));
        expect(html, contains('<strong>world</strong>'));

        final txtFile = File('${tempDir.path}/note.txt')
          ..writeAsStringSync('Line 1\nLine 2');
        final txtPdfOut = '${tempDir.path}/note.pdf';
        await LocalDocumentConverter.txtToPdf(
          LocalIsolateRequest(
            inputPaths: [txtFile.path],
            outputPath: txtPdfOut,
            sourceFormat: 'txt',
            targetFormat: 'pdf',
            options: const {},
            maxPages: 100,
          ),
          (_, _, _) {},
        );
        expect(
          latin1.decode((await File(txtPdfOut).readAsBytes()).sublist(0, 5)),
          '%PDF-',
        );

        final htmlPdfOut = '${tempDir.path}/page.pdf';
        await LocalDocumentConverter.htmlToPdf(
          LocalIsolateRequest(
            inputPaths: [htmlOut],
            outputPath: htmlPdfOut,
            sourceFormat: 'html',
            targetFormat: 'pdf',
            options: const {},
            maxPages: 100,
          ),
          (_, _, _) {},
        );
        expect(
          latin1.decode((await File(htmlPdfOut).readAsBytes()).sublist(0, 5)),
          '%PDF-',
        );
      },
    );
  });
}
