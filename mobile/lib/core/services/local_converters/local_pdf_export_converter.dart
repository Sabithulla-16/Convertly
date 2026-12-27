import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

/// Callback that renders a 1-based PDF page into raw RGBA/BGRA pixels.
typedef PdfPageImageRenderer =
    Future<img.Image?> Function(int pageNumber, int dpi);

/// On-device PDF export converters:
/// - `pdf -> jpg` / `pdf -> png` (single image for 1 page, ZIP for multiple pages)
/// - `pdf -> txt` (text extraction via PDFium with pure-Dart stream fallback)
abstract final class LocalPdfExportConverter {
  static const int defaultMaxPages = 50;

  /// Resolves which 1-based pages to render based on `page_mode` and `pages`,
  /// enforcing [maxPages] and throwing [ValidationError] on invalid input.
  static List<int> resolveSelectedPages({
    required int totalPages,
    required Map<String, dynamic> options,
    int maxPages = defaultMaxPages,
  }) {
    final mode = options['page_mode']?.toString() ?? 'all';
    final rawPages = options['pages']?.toString().trim() ?? '';
    final List<int> selected;
    if (mode == 'range' || (mode != 'all' && rawPages.isNotEmpty)) {
      try {
        selected = PageRangeParser.parse(rawPages, totalPages: totalPages);
      } on FormatException catch (e) {
        throw ValidationError(
          friendlyMessage: e.message,
          nextAction: 'Enter pages like 1-3, 5.',
        );
      }
    } else if (rawPages.isNotEmpty) {
      try {
        selected = PageRangeParser.parse(rawPages, totalPages: totalPages);
      } on FormatException catch (e) {
        throw ValidationError(
          friendlyMessage: e.message,
          nextAction: 'Enter pages like 1-3, 5.',
        );
      }
    } else {
      selected = List<int>.generate(totalPages, (i) => i + 1);
    }

    if (selected.length > maxPages) {
      throw ValidationError(
        friendlyMessage:
            'You can convert up to $maxPages pages at once (selected ${selected.length}).',
        nextAction: 'Select a smaller page range.',
      );
    }
    return selected;
  }

  static Future<LocalIsolateCompleted> pdfToImages(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(request.inputPaths.first);
    } on PdfPasswordException {
      throw const PdfPasswordError();
    } on Object catch (e) {
      if (e.toString().toLowerCase().contains('password')) {
        throw const PdfPasswordError();
      }
      throw const LocalUnreadableFileError();
    }

    try {
      return await pdfToImagesFromPageCount(
        totalPages: doc.pages.length,
        request: request,
        onProgress: onProgress,
        renderPage: (pageNumber, dpi) async {
          final page = doc.pages[pageNumber - 1];
          final scale = dpi / 72.0;
          final width = (page.width * scale).round().clamp(1, 8000);
          final height = (page.height * scale).round().clamp(1, 8000);
          final rendered = await page.render(
            fullWidth: width.toDouble(),
            fullHeight: height.toDouble(),
          );
          if (rendered == null) return null;
          try {
            return img.Image.fromBytes(
              width: rendered.width,
              height: rendered.height,
              bytes: rendered.pixels.buffer,
              numChannels: 4,
              order: img.ChannelOrder.bgra,
            );
          } finally {
            rendered.dispose();
          }
        },
      );
    } finally {
      await doc.dispose();
    }
  }

  /// Renders selected pages one at a time using [renderPage]; outputs a single
  /// image when 1 page is selected, or a ZIP archive when multiple pages are selected.
  static Future<LocalIsolateCompleted> pdfToImagesFromPageCount({
    required int totalPages,
    required LocalIsolateRequest request,
    required void Function(int currentItem, int totalItems, double fraction)
    onProgress,
    required PdfPageImageRenderer renderPage,
  }) async {
    final dpi = ((request.options['dpi'] as num?)?.toInt() ?? 150).clamp(
      72,
      300,
    );
    final quality = ((request.options['quality'] as num?)?.toInt() ?? 85).clamp(
      1,
      100,
    );
    final targetExt = request.targetFormat.toLowerCase() == 'png'
        ? 'png'
        : 'jpg';
    final effectiveCap = request.maxPages > 0
        ? request.maxPages
        : defaultMaxPages;

    final selectedPages = resolveSelectedPages(
      totalPages: totalPages,
      options: request.options,
      maxPages: effectiveCap,
    );

    if (selectedPages.length == 1) {
      final pageNum = selectedPages.first;
      onProgress(0, 1, 0.1);
      final image = await renderPage(pageNum, dpi);
      if (image == null) {
        throw const JobFailedError(
          friendlyMessage: 'Could not render the selected PDF page.',
          nextAction: 'Try again with a different PDF.',
        );
      }
      final encoded = targetExt == 'png'
          ? img.encodePng(image)
          : img.encodeJpg(image, quality: quality);

      final singleOutPath = request.outputPath.toLowerCase().endsWith('.zip')
          ? '${request.outputPath.substring(0, request.outputPath.length - 4)}.$targetExt'
          : request.outputPath;
      final outFile = File(singleOutPath);
      await outFile.writeAsBytes(encoded, flush: true);
      onProgress(1, 1, 1);

      return LocalIsolateCompleted(
        outputPath: outFile.path,
        outputSizeBytes: encoded.length,
      );
    }

    final archive = Archive();
    final total = selectedPages.length;
    for (var i = 0; i < total; i++) {
      final pageNum = selectedPages[i];
      onProgress(i, total, i / total);
      final image = await renderPage(pageNum, dpi);
      if (image == null) continue;
      final encoded = targetExt == 'png'
          ? img.encodePng(image)
          : img.encodeJpg(image, quality: quality);
      final name = 'page_${pageNum.toString().padLeft(3, '0')}.$targetExt';
      archive.addFile(ArchiveFile(name, encoded.length, encoded));
      onProgress(i + 1, total, (i + 1) / total);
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
    onProgress(total, total, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: zipBytes.length,
    );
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
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: utf8.encode(text).length,
    );
  }

  static String _extractFallbackText(Uint8List bytes) {
    final raw = latin1.decode(bytes);
    final matches = _extractPdfTextOperators(raw);
    if (matches.isNotEmpty) return matches.join('\n');

    // Also inspect FlateDecode-compressed PDF streams.
    final extracted = <String>[];
    var searchFrom = 0;
    while (true) {
      final streamIdx = raw.indexOf('stream', searchFrom);
      if (streamIdx == -1) break;
      // Avoid matching the trailing "stream" inside "endstream".
      if (streamIdx >= 3 && raw.substring(streamIdx - 3, streamIdx) == 'end') {
        searchFrom = streamIdx + 6;
        continue;
      }
      var dataStart = streamIdx + 6;
      if (dataStart < bytes.length && bytes[dataStart] == 0x0D) dataStart++;
      if (dataStart < bytes.length && bytes[dataStart] == 0x0A) dataStart++;
      final endIdx = raw.indexOf('endstream', dataStart);
      if (endIdx == -1) break;
      var dataEnd = endIdx;
      if (dataEnd > dataStart && bytes[dataEnd - 1] == 0x0A) dataEnd--;
      if (dataEnd > dataStart && bytes[dataEnd - 1] == 0x0D) dataEnd--;
      if (dataEnd > dataStart) {
        try {
          final inflated = zlib.decode(bytes.sublist(dataStart, dataEnd));
          extracted.addAll(_extractPdfTextOperators(latin1.decode(inflated)));
        } on Object {
          // Ignore non-zlib or malformed streams in fallback mode.
        }
      }
      searchFrom = endIdx + 9;
    }
    return extracted.join('\n');
  }

  static List<String> _extractPdfTextOperators(String content) {
    final stringLiteral = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)');
    final operatorPattern = RegExp(
      r'\(([^()\\]*(?:\\.[^()\\]*)*)\)\s*Tj|\[((?:[^\]\\]|\\.)*)\]\s*TJ',
    );
    final results = <String>[];
    for (final match in operatorPattern.allMatches(content)) {
      final tj = match.group(1);
      if (tj != null) {
        results.add(_unescapePdfLiteral(tj));
        continue;
      }
      final arrayBody = match.group(2);
      if (arrayBody != null) {
        final joined = stringLiteral
            .allMatches(arrayBody)
            .map((m) => _unescapePdfLiteral(m.group(1)!))
            .join();
        if (joined.isNotEmpty) {
          results.add(joined);
        }
      }
    }
    return results;
  }

  static String _unescapePdfLiteral(String value) => value
      .replaceAll(r'\(', '(')
      .replaceAll(r'\)', ')')
      .replaceAll(r'\\', r'\');
}
