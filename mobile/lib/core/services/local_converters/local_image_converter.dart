import 'dart:io';
import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

/// Encodes a raster image file at [sourcePath] into WebP bytes at [quality].
typedef WebpFileEncoder =
    Future<Uint8List?> Function(String sourcePath, int quality);

/// On-device raster image converter supporting JPG, JPEG, PNG, GIF, BMP, TIFF,
/// ICO, and WEBP, with quality, resize, rotate, EXIF strip, and ICO framing options.
abstract final class LocalImageConverter {
  static Future<LocalIsolateCompleted> convert(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction)
    onProgress, {
    WebpFileEncoder? webpEncoder,
  }) async {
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
    final Uint8List encoded;
    if (request.targetFormat.toLowerCase() == 'webp') {
      encoded = await _encodeWebp(
        processed,
        tempDir: File(request.outputPath).parent,
        quality: quality,
        webpEncoder: webpEncoder ?? _defaultWebpEncoder,
      );
    } else {
      encoded = _encodeImage(
        processed,
        request.targetFormat,
        quality: quality,
        options: request.options,
      );
    }

    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(encoded, flush: true);
    onProgress(1, 1, 1);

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
    Map<String, dynamic> options = const {},
  }) {
    final dst = targetFormat.toLowerCase();
    return switch (dst) {
      'jpg' || 'jpeg' => img.encodeJpg(image, quality: quality),
      'png' => img.encodePng(image),
      'gif' => img.encodeGif(image),
      'bmp' => img.encodeBmp(image),
      'tiff' || 'tif' => img.encodeTiff(image),
      'ico' => _encodeIco(
        image,
        mode: options['ico_mode']?.toString() ?? 'fit_transparent',
        bgColorKey: options['ico_bg_color']?.toString() ?? 'white',
      ),
      _ => throw ValidationError(
        friendlyMessage:
            'Encoding to ${dst.toUpperCase()} is not supported on this device.',
        nextAction: 'Choose JPG, PNG, GIF, BMP, TIFF, or ICO.',
      ),
    };
  }

  static const List<int> icoSizes = [16, 32, 48, 64, 128, 256];

  static Uint8List _encodeIco(
    img.Image image, {
    String mode = 'fit_transparent',
    String bgColorKey = 'white',
  }) {
    final rgbaSource = image.numChannels == 4
        ? image
        : image.convert(numChannels: 4);

    final pngEntries = <Uint8List>[];
    for (final size in icoSizes) {
      final square = _prepareSquareIcoFrame(
        rgbaSource,
        size: size,
        mode: mode,
        bgColorKey: bgColorKey,
      );
      pngEntries.add(img.encodePng(square));
    }

    return _packIcoContainer(icoSizes, pngEntries);
  }

  static img.Image _prepareSquareIcoFrame(
    img.Image source, {
    required int size,
    required String mode,
    required String bgColorKey,
  }) {
    if (mode == 'crop_square') {
      final side = source.width < source.height ? source.width : source.height;
      final offsetX = (source.width - side) ~/ 2;
      final offsetY = (source.height - side) ~/ 2;
      final cropped = img.copyCrop(
        source,
        x: offsetX,
        y: offsetY,
        width: side,
        height: side,
      );
      return img.copyResize(
        cropped,
        width: size,
        height: size,
        interpolation: img.Interpolation.cubic,
      );
    }

    // Fit proportionally into size x size without cropping.
    final scale = source.width >= source.height
        ? size / source.width
        : size / source.height;
    final targetW = (source.width * scale).round().clamp(1, size);
    final targetH = (source.height * scale).round().clamp(1, size);

    final resized = img.copyResize(
      source,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.cubic,
    );

    final canvas = img.Image(width: size, height: size, numChannels: 4);
    if (mode == 'fit_color') {
      final (r, g, b) = _icoBackgroundRgb(bgColorKey);
      img.fill(canvas, color: img.ColorRgba8(r, g, b, 255));
    } else {
      img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));
    }

    final dstX = (size - targetW) ~/ 2;
    final dstY = (size - targetH) ~/ 2;
    return img.compositeImage(canvas, resized, dstX: dstX, dstY: dstY);
  }

  static (int, int, int) _icoBackgroundRgb(String key) {
    return switch (key) {
      'black' => (0, 0, 0),
      'emerald' => (5, 150, 105),
      'forest' => (6, 78, 59),
      _ => (255, 255, 255),
    };
  }

  /// Packs PNG-encoded square frames into a standard multi-size ICO container.
  static Uint8List _packIcoContainer(
    List<int> sizes,
    List<Uint8List> pngEntries,
  ) {
    const headerSize = 6;
    const dirEntrySize = 16;
    final count = sizes.length;
    var offset = headerSize + count * dirEntrySize;

    final totalLength =
        offset + pngEntries.fold<int>(0, (sum, entry) => sum + entry.length);
    final out = Uint8List(totalLength);
    final data = ByteData.sublistView(out)
      // ICONDIR header: reserved=0, type=1 (ICO), count=N
      ..setUint16(0, 0, Endian.little)
      ..setUint16(2, 1, Endian.little)
      ..setUint16(4, count, Endian.little);

    for (var i = 0; i < count; i++) {
      final size = sizes[i];
      final png = pngEntries[i];
      final entryOffset = headerSize + i * dirEntrySize;
      final dimByte = size >= 256 ? 0 : size;

      out
        ..[entryOffset] =
            dimByte // bWidth
        ..[entryOffset + 1] =
            dimByte // bHeight
        ..[entryOffset + 2] =
            0 // bColorCount
        ..[entryOffset + 3] = 0; // bReserved
      data
        ..setUint16(entryOffset + 4, 1, Endian.little) // wPlanes
        ..setUint16(entryOffset + 6, 32, Endian.little) // wBitCount
        ..setUint32(entryOffset + 8, png.length, Endian.little) // dwBytesInRes
        ..setUint32(entryOffset + 12, offset, Endian.little); // dwImageOffset

      out.setRange(offset, offset + png.length, png);
      offset += png.length;
    }

    return out;
  }

  static Future<Uint8List?> _defaultWebpEncoder(
    String sourcePath,
    int quality,
  ) {
    return FlutterImageCompress.compressWithFile(
      sourcePath,
      quality: quality,
      format: CompressFormat.webp,
    );
  }

  static Future<Uint8List> _encodeWebp(
    img.Image image, {
    required Directory tempDir,
    required int quality,
    required WebpFileEncoder webpEncoder,
  }) async {
    final tempPng = File(
      '${tempDir.path}${Platform.pathSeparator}webp_stage_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    try {
      await tempPng.writeAsBytes(img.encodePng(image), flush: true);
      final webpBytes = await webpEncoder(tempPng.path, quality);
      if (webpBytes == null || webpBytes.isEmpty) {
        throw const JobFailedError(
          friendlyMessage: 'Could not encode WebP on this device.',
          nextAction: 'Retrying on the server if available.',
        );
      }
      return webpBytes;
    } on AppError {
      rethrow;
    } on Object {
      throw const JobFailedError(
        friendlyMessage: 'Could not encode WebP on this device.',
        nextAction: 'Retrying on the server if available.',
      );
    } finally {
      try {
        if (tempPng.existsSync()) {
          await tempPng.delete();
        }
      } on Object {
        // Best-effort cleanup.
      }
    }
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
