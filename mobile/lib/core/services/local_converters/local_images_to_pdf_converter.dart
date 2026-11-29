import 'dart:io';
import 'dart:math' as math;

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Quality presets for on-device Images -> PDF.
enum ImagesToPdfQuality {
  original,
  balanced,
  small,
}

/// Converts one or more images into a PDF one image at a time, applying EXIF
/// orientation and optional downscaling (`balanced` default: ~2200 px long edge,
/// JPEG quality 82).
abstract final class LocalImagesToPdfConverter {
  static Future<LocalIsolateCompleted> convert(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    final total = request.inputPaths.length;
    if (total == 0) {
      throw const ValidationError(
        friendlyMessage: 'No images were selected.',
        nextAction: 'Select at least one image and try again.',
      );
    }

    final preset = _parsePreset(request.options['quality_preset']);
    final rotate = _asInt(request.options['rotate']) ?? 0;

    final doc = pw.Document();

    for (var i = 0; i < total; i++) {
      onProgress(i, total, i / total);
      final bytes = await File(request.inputPaths[i]).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw ValidationError(
          friendlyMessage: 'Image ${i + 1} could not be decoded.',
          nextAction: 'Remove the unreadable image and try again.',
        );
      }

      var frame = img.bakeOrientation(decoded);
      if (rotate == 90 || rotate == 180 || rotate == 270) {
        frame = img.copyRotate(frame, angle: rotate);
      }

      final (maxEdge, jpegQuality) = switch (preset) {
        ImagesToPdfQuality.original => (null, 95),
        ImagesToPdfQuality.balanced => (2200, 82),
        ImagesToPdfQuality.small => (1400, 70),
      };

      if (maxEdge != null) {
        final longest = math.max(frame.width, frame.height);
        if (longest > maxEdge) {
          if (frame.width >= frame.height) {
            frame = img.copyResize(frame, width: maxEdge);
          } else {
            frame = img.copyResize(frame, height: maxEdge);
          }
        }
      }

      final encodedJpeg = img.encodeJpg(frame, quality: jpegQuality);
      final pdfImage = pw.MemoryImage(encodedJpeg);
      final pageFormat = PdfPageFormat(
        frame.width.toDouble(),
        frame.height.toDouble(),
      );

      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Center(
            child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
          ),
        ),
      );
      onProgress(i + 1, total, (i + 1) / total);
    }

    final pdfBytes = await doc.save();
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(pdfBytes, flush: true);
    onProgress(total, total, 1.0);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: pdfBytes.length,
    );
  }

  static ImagesToPdfQuality _parsePreset(Object? value) {
    final s = value?.toString().trim().toLowerCase();
    return switch (s) {
      'original' => ImagesToPdfQuality.original,
      'small' => ImagesToPdfQuality.small,
      _ => ImagesToPdfQuality.balanced,
    };
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
