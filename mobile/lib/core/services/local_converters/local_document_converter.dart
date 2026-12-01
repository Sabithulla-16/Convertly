import 'dart:convert';
import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// On-device converters for XLSX<>CSV, Markdown->HTML, TXT->PDF, and HTML->PDF.
abstract final class LocalDocumentConverter {
  static Future<LocalIsolateCompleted> xlsxToCsv(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final bytes = await File(request.inputPaths.first).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'The spreadsheet has no sheets to convert.',
        nextAction: 'Choose a valid XLSX file.',
      );
    }

    final firstSheet = excel.tables.values.first;
    final rows = <List<dynamic>>[];
    for (final row in firstSheet.rows) {
      rows.add(
        row.map((cell) => cell?.value?.toString() ?? '').toList(),
      );
    }

    final encoded = csv.encode(rows);
    final outFile = File(request.outputPath);
    await outFile.writeAsString(encoded, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: await outFile.length(),
    );
  }

  static Future<LocalIsolateCompleted> csvToXlsx(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final raw = await File(request.inputPaths.first).readAsString();
    final rows = csv.decode(raw);

    final excel = Excel.createExcel();
    final sheetName = excel.getDefaultSheet() ?? 'Sheet1';
    final sheet = excel[sheetName];

    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final value = row[c];
        final cellIndex = CellIndex.indexByColumnRow(
          columnIndex: c,
          rowIndex: r,
        );
        if (value is int) {
          sheet.updateCell(cellIndex, IntCellValue(value));
        } else if (value is double) {
          sheet.updateCell(cellIndex, DoubleCellValue(value));
        } else if (value is bool) {
          sheet.updateCell(cellIndex, BoolCellValue(value));
        } else {
          sheet.updateCell(cellIndex, TextCellValue(value.toString()));
        }
      }
    }

    final bytes = excel.encode();
    if (bytes == null) {
      throw const JobFailedError(
        friendlyMessage: 'Could not create the XLSX spreadsheet.',
        nextAction: 'Check the CSV file and try again.',
      );
    }

    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(bytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: bytes.length,
    );
  }

  static Future<LocalIsolateCompleted> markdownToHtml(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final raw = await File(request.inputPaths.first).readAsString();
    final body = md.markdownToHtml(
      raw,
      extensionSet: md.ExtensionSet.gitHubFlavored,
    );
    final html =
        '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
body { font-family: sans-serif; line-height: 1.6; max-width: 760px; margin: 2rem auto; padding: 0 1rem; }
pre, code { font-family: monospace; background: #f4f4f5; padding: 0.15rem 0.35rem; border-radius: 4px; }
pre { padding: 0.75rem; overflow-x: auto; }
table { border-collapse: collapse; width: 100%; }
th, td { border: 1px solid #d4d4d8; padding: 0.4rem 0.6rem; text-align: left; }
</style>
</head>
<body>
$body
</body>
</html>
''';

    final outFile = File(request.outputPath);
    await outFile.writeAsString(html, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: utf8.encode(html).length,
    );
  }

  static Future<LocalIsolateCompleted> txtToPdf(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final raw = await File(request.inputPaths.first).readAsString();
    final lines = const LineSplitter().convert(raw);

    final doc = pw.Document()
      ..addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          build: (_) => [
            for (final line in lines)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  line.isEmpty ? ' ' : line,
                  style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
                ),
              ),
          ],
        ),
      );

    final pdfBytes = await doc.save();
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(pdfBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: pdfBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> htmlToPdf(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final rawHtml = await File(request.inputPaths.first).readAsString();

    List<int> pdfBytes;
    final warnings = <String>[];
    try {
      // Printing.convertHtml requires a platform channel (available on Android/iOS).
      // ignore: deprecated_member_use
      pdfBytes = await Printing.convertHtml(
        html: rawHtml,
      );
    } on Object {
      // Fallback for headless isolates / tests: extract readable text into PDF.
      warnings.add(
        'Rendered simplified HTML layout on this device.',
      );
      final plainText = rawHtml
          .replaceAll(
            RegExp(r'<(script|style)[^>]*>.*?</\1>', dotAll: true),
            '',
          )
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(
            RegExp('</(p|div|h[1-6]|li|tr)>', caseSensitive: false),
            '\n',
          )
          .replaceAll(RegExp('<[^>]+>'), '')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .trim();

      final doc = pw.Document()
        ..addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(36),
            build: (_) => [
              for (final line in const LineSplitter().convert(plainText))
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Text(
                    line.isEmpty ? ' ' : line,
                    style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
                  ),
                ),
            ],
          ),
        );
      pdfBytes = await doc.save();
    }

    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(pdfBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: pdfBytes.length,
      warnings: warnings,
    );
  }
}
