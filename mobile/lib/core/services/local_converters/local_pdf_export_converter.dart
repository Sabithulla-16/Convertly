import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

/// On-device PDF export converters:
/// - `pdf -> jpg` / `pdf -> png` (rendered page-by-page into a ZIP archive)
/// - `pdf -> txt` (text extraction via PDFium with pure-Dart stream fallback)
abstract final class LocalPdfExportConverter {
  static Future<LocalIsolateCompleted> pdfToImages(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    final dpi = ((request.options['dpi'] as num?)?.toInt() ?? 150).clamp(
      36,
      300,
    );
    final targetExt = request.targetFormat.toLowerCase() == 'png'
        ? 'png'
        : 'jpg';

    final doc = await PdfDocument.openFile(request.inputPaths.first);
    try {
      final pageCount = doc.pages.length;
      if (pageCount > request.maxPages) {
        throw ValidationError(
          friendlyMessage:
              'PDF has $pageCount pages, which exceeds the ${request.maxPages}-page limit.',
          nextAction: 'Split the PDF into smaller parts first.',
        );
      }

      final archive = Archive();
      for (var i = 0; i < pageCount; i++) {
        onProgress(i, pageCount, i / pageCount);
        final page = doc.pages[i];
        final scale = dpi / 72.0;
        final width = (page.width * scale).round().clamp(1, 8000);
        final height = (page.height * scale).round().clamp(1, 8000);
        final rendered = await page.render(
          fullWidth: width.toDouble(),
          fullHeight: height.toDouble(),
        );
        if (rendered == null) continue;
        try {
          final image = img.Image.fromBytes(
            width: rendered.width,
            height: rendered.height,
            bytes: rendered.pixels.buffer,
            numChannels: 4,
            order: img.ChannelOrder.bgra,
          );
          final encoded = targetExt == 'png'
              ? img.encodePng(image)
              : img.encodeJpg(image, quality: 88);
          final name = 'page_${(i + 1).toString().padLeft(3, '0')}.$targetExt';
          archive.addFile(ArchiveFile(name, encoded.length, encoded));
        } finally {
          rendered.dispose();
        }
        onProgress(i + 1, pageCount, (i + 1) / pageCount);
      }

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) {
        throw const JobFailedError(
          friendlyMessage: 'Could not package rendered pages into a ZIP file.',
          nextAction: 'Try again with a different PDF.',
        );
      }

      final outFile = File(request.outputPath);
      await outFile.writeAsBytes(zipBytes, flush: true);
      onProgress(pageCount, pageCount, 1.0);

      return LocalIsolateCompleted(
        outputPath: outFile.path,
        outputSizeBytes: zipBytes.length,
      );
    } finally {
      await doc.dispose();
    }
  }

  static Future<LocalIsolateCompleted> pdfToTxt(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.1);
    final buffer = StringBuffer();

    try {
      final doc = await PdfDocument.openFile(request.inputPaths.first);
      try {
        final pageCount = doc.pages.length;
        for (var i = 0; i < pageCount; i++) {
          onProgress(i, pageCount, (i + 1) / pageCount);
          final pageText = await doc.pages[i].loadText();
          if (pageText != null && pageText.fullText.trim().isNotEmpty) {
            buffer.writeln(pageText.fullText.trimRight());
            if (i < pageCount - 1) buffer.writeln();
          }
        }
      } finally {
        await doc.dispose();
      }
    } on Object {
      // Fallback for headless isolates/tests without PDFium native binary:
      // extract literal text operators `(text) Tj` from uncompressed streams.
      final bytes = await File(request.inputPaths.first).readAsBytes();
      buffer.write(_extractFallbackText(bytes));
    }

    final text = buffer.toString();
    final outFile = File(request.outputPath);
    await outFile.writeAsString(text, flush: true);
    onProgress(1, 1, 1.0);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: utf8.encode(text).length,
    );
  }

  static String _extractFallbackText(Uint8List bytes) {
    final raw = latin1.decode(bytes);
    final matches = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)\s*Tj')
        .allMatches(raw)
        .map((m) => m.group(1)!.replaceAll(r'\(', '(').replaceAll(r'\)', ')'))
        .toList();
    return matches.join('\n');
  }
}
