import 'dart:io';
import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:image/image.dart' as img;

/// On-device raster image converter supporting JPG, JPEG, PNG, GIF, BMP, TIFF,
/// ICO, and WEBP decoding, with quality, resize, rotate, and EXIF strip options.
abstract final class LocalImageConverter {
  static Future<LocalIsolateCompleted> convert(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.1);
    final inputBytes = await File(request.inputPaths.first).readAsBytes();
    final decoded = _decodeImage(inputBytes, request.sourceFormat);
    if (decoded == null) {
      throw const ValidationError(
        friendlyMessage: 'The selected image could not be read.',
        nextAction: 'Try another image file.',
      );
    }

    onProgress(0, 1, 0.4);
    var processed = img.bakeOrientation(decoded);

    // Resize if width or height is provided.
    final width = _asInt(request.options['width']);
    final height = _asInt(request.options['height']);
    final keepAspect = request.options['keep_aspect'] != false;

    if (width != null || height != null) {
      if (keepAspect) {
        processed = img.copyResize(
          processed,
          width: width,
          height: height,
          maintainAspect: true,
        );
      } else {
        processed = img.copyResize(
          processed,
          width: width ?? processed.width,
          height: height ?? processed.height,
          maintainAspect: false,
        );
      }
    }

    // Rotate if requested.
    final rotate = _asInt(request.options['rotate']) ?? 0;
    if (rotate != 0 && (rotate == 90 || rotate == 180 || rotate == 270)) {
      processed = img.copyRotate(processed, angle: rotate);
    }

    // Strip metadata (EXIF/XMP/IPTC) if requested.
    final stripMetadata = request.options['strip_metadata'] == true;
    if (stripMetadata) {
      processed.exif.clear();
    }

    onProgress(1, 1, 0.75);
    final quality = (_asInt(request.options['quality']) ?? 85).clamp(1, 100);
    final encoded = _encodeImage(
      processed,
      request.targetFormat,
      quality: quality,
    );

    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(encoded, flush: true);
    onProgress(1, 1, 1.0);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: encoded.length,
    );
  }

  static img.Image? _decodeImage(Uint8List bytes, String sourceFormat) {
    final src = sourceFormat.toLowerCase();
    return switch (src) {
      'jpg' || 'jpeg' => img.decodeJpg(bytes),
      'png' => img.decodePng(bytes),
      'webp' => img.decodeWebP(bytes),
      'gif' => img.decodeGif(bytes),
      'bmp' => img.decodeBmp(bytes),
      'tiff' || 'tif' => img.decodeTiff(bytes),
      'ico' => img.decodeIco(bytes),
      _ => img.decodeImage(bytes),
    };
  }

  static Uint8List _encodeImage(
    img.Image image,
    String targetFormat, {
    required int quality,
  }) {
    final dst = targetFormat.toLowerCase();
    return switch (dst) {
      'jpg' || 'jpeg' => img.encodeJpg(image, quality: quality),
      'png' => img.encodePng(image),
      'gif' => img.encodeGif(image),
      'bmp' => img.encodeBmp(image),
      'tiff' || 'tif' => img.encodeTiff(image),
      'ico' => _encodeIco(image),
      _ => throw ValidationError(
        friendlyMessage:
            'Encoding to ${dst.toUpperCase()} is not supported on this device.',
        nextAction: 'Choose JPG, PNG, GIF, BMP, TIFF, or ICO.',
      ),
    };
  }

  static Uint8List _encodeIco(img.Image image) {
    final resized = (image.width > 256 || image.height > 256)
        ? img.copyResize(image, width: 256, height: 256, maintainAspect: true)
        : image;
    return img.encodeIco(resized);
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
