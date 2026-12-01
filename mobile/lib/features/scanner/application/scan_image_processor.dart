import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Non-destructive image processing and export pipeline for scanned pages.
abstract final class ScanImageProcessor {
  /// Renders a live-filtered preview JPEG from [proxyPath] WITHOUT applying
  /// perspective crop (so corner handles remain aligned to the proxy image).
  static Future<Uint8List> renderPreviewJpeg({
    required String proxyPath,
    required PageEdit edit,
    int maxEdgePx = 600,
  }) {
    return Isolate.run(() async {
      final file = File(proxyPath);
      if (!file.existsSync()) {
        throw const LocalUnreadableFileError();
      }
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) {
        throw const LocalUnreadableFileError();
      }
      final scaled = _downscaleIfNeeded(decoded, maxEdgePx);
      var processed = applyFilter(scaled, filter: edit.filter);
      processed = applyBrightnessContrast(
        processed,
        brightness: edit.brightness,
        contrast: edit.contrast,
      );
      return img.encodeJpg(processed, quality: 84);
    });
  }

  /// Regenerates both the edited preview JPEG and thumbnail JPEG on disk from
  /// [originalPath] (falling back to [proxyPath] if original is unavailable)
  /// with [edit] (crop, rotation, filter, brightness, contrast) applied.
  static Future<void> regeneratePreviewAndThumbnail({
    required String originalPath,
    required String proxyPath,
    required String newPreviewPath,
    required String newThumbPath,
    required PageEdit edit,
  }) {
    return Isolate.run(() async {
      final origFile = File(originalPath);
      final srcFile = origFile.existsSync() ? origFile : File(proxyPath);
      if (!srcFile.existsSync()) return;
      final decoded = img.decodeImage(await srcFile.readAsBytes());
      if (decoded == null) return;
      final oriented = origFile.existsSync()
          ? img.bakeOrientation(decoded)
          : decoded;
      final editedPreview = applyPageEdit(
        oriented,
        edit: edit,
        maxEdgePx: ScanLimits.proxyMaxEdgePx,
      );
      await File(newPreviewPath).writeAsBytes(
        img.encodeJpg(editedPreview, quality: 86),
        flush: true,
      );
      final thumb = _downscaleIfNeeded(
        editedPreview,
        ScanLimits.thumbMaxEdgePx,
      );
      await File(newThumbPath).writeAsBytes(
        img.encodeJpg(thumb, quality: 78),
        flush: true,
      );
    });
  }

  /// Regenerates a thumbnail JPEG on disk with [edit] (crop, rotation, filter,
  /// brightness, contrast) applied.
  static Future<void> regenerateThumbnail({
    required String proxyPath,
    required String thumbPath,
    required PageEdit edit,
  }) {
    return Isolate.run(() async {
      final file = File(proxyPath);
      if (!file.existsSync()) return;
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) return;
      final processed = applyPageEdit(
        decoded,
        edit: edit,
        maxEdgePx: ScanLimits.thumbMaxEdgePx,
      );
      await File(thumbPath).writeAsBytes(
        img.encodeJpg(processed, quality: 78),
        flush: true,
      );
    });
  }

  /// Renders a small filter-thumbnail JPEG from a page's thumbnail image.
  static Future<Uint8List> renderFilterThumb({
    required String thumbPath,
    required ScanFilter filter,
    int rotationQuarterTurns = 0,
  }) {
    return Isolate.run(() async {
      final file = File(thumbPath);
      if (!file.existsSync()) {
        throw const LocalUnreadableFileError();
      }
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) {
        throw const LocalUnreadableFileError();
      }
      var current = decoded;
      final turns = rotationQuarterTurns % 4;
      if (turns != 0) {
        current = img.copyRotate(current, angle: turns * 90);
      }
      final filtered = applyFilter(current, filter: filter);
      return img.encodeJpg(filtered, quality: 75);
    });
  }

  /// Renders a single original page with its [PageEdit] and [quality] preset
  /// in a background isolate.
  static Future<Uint8List> renderExportPageBytes({
    required String originalPath,
    required PageEdit edit,
    required ScanExportFormat format,
    required ScanQualityPreset quality,
  }) {
    return Isolate.run(() async {
      final file = File(originalPath);
      if (!file.existsSync()) {
        throw const LocalUnreadableFileError();
      }
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) {
        throw const LocalUnreadableFileError();
      }
      final oriented = img.bakeOrientation(decoded);
      final processed = applyPageEdit(
        oriented,
        edit: edit,
        maxEdgePx: quality.maxEdgePx,
      );
      return format == ScanExportFormat.png
          ? img.encodePng(processed)
          : img.encodeJpg(processed, quality: quality.jpegQuality);
    });
  }

  /// Applies crop/perspective warp, rotation, filter, brightness, and contrast
  /// non-destructively to [source].
  static img.Image applyPageEdit(
    img.Image source, {
    required PageEdit edit,
    int? maxEdgePx,
  }) {
    var current = source;

    // 1. Perspective warp when corners differ from fullImage.
    final quad = edit.corners.clampToUnit();
    if (quad != ScanQuad.fullImage && quad.isValidConvex()) {
      final w = current.width;
      final h = current.height;
      final tl = img.Point(quad.topLeft.x * w, quad.topLeft.y * h);
      final tr = img.Point(quad.topRight.x * w, quad.topRight.y * h);
      final br = img.Point(quad.bottomRight.x * w, quad.bottomRight.y * h);
      final bl = img.Point(quad.bottomLeft.x * w, quad.bottomLeft.y * h);

      final topW = _dist(tl, tr);
      final bottomW = _dist(bl, br);
      final leftH = _dist(tl, bl);
      final rightH = _dist(tr, br);

      final outW = math.max(16, math.max(topW, bottomW).round());
      final outH = math.max(16, math.max(leftH, rightH).round());
      final out = img.Image(width: outW, height: outH);
      current = img.copyRectify(
        current,
        topLeft: tl,
        topRight: tr,
        bottomLeft: bl,
        bottomRight: br,
        toImage: out,
        interpolation: img.Interpolation.linear,
      );
    }

    // 2. Rotation in 90-degree increments.
    final turns = edit.rotationQuarterTurns % 4;
    if (turns != 0) {
      current = img.copyRotate(current, angle: turns * 90);
    }

    // 3. Downscale to maxEdgePx if needed.
    if (maxEdgePx != null) {
      current = _downscaleIfNeeded(current, maxEdgePx);
    }

    // 4. Filter.
    current = applyFilter(current, filter: edit.filter);

    // 5. Brightness & contrast adjustments.
    current = applyBrightnessContrast(
      current,
      brightness: edit.brightness,
      contrast: edit.contrast,
    );

    return current;
  }

  static img.Image applyFilter(
    img.Image source, {
    required ScanFilter filter,
  }) {
    return switch (filter) {
      ScanFilter.original => source.clone(),
      ScanFilter.grayscale => _applyGrayscale(source),
      ScanFilter.autoEnhance => _applyAutoEnhance(source),
      ScanFilter.magicColor => _applyMagicColor(source),
      ScanFilter.removeShadows => _applyRemoveShadows(source),
      ScanFilter.sharpen => _applySharpen(source),
      ScanFilter.whiteboard => _applyWhiteboard(source),
      ScanFilter.receipt => _applyReceipt(source),
      ScanFilter.warm => _applyWarm(source),
      ScanFilter.blackAndWhite => _applyBlackAndWhite(source),
    };
  }

  static img.Image _applyGrayscale(img.Image source) {
    final out = source.clone();
    for (final p in out) {
      final l = ((p.r.toInt() * 77 + p.g.toInt() * 150 + p.b.toInt() * 29) >> 8)
          .clamp(0, 255);
      p
        ..r = l
        ..g = l
        ..b = l;
    }
    return out;
  }

  static img.Image _applyAutoEnhance(img.Image source) {
    final out = source.clone();
    final hist = List<int>.filled(256, 0);
    var total = 0;
    for (final p in out) {
      final l = ((p.r.toInt() * 77 + p.g.toInt() * 150 + p.b.toInt() * 29) >> 8)
          .clamp(0, 255);
      hist[l]++;
      total++;
    }
    if (total == 0) return out;

    // 1% percentile histogram stretch
    final lowCut = (total * 0.01).round();
    final highCut = (total * 0.99).round();
    var cum = 0;
    var minL = 0;
    var maxL = 255;
    for (var i = 0; i < 256; i++) {
      cum += hist[i];
      if (cum >= lowCut) {
        minL = i;
        break;
      }
    }
    cum = 0;
    for (var i = 0; i < 256; i++) {
      cum += hist[i];
      if (cum >= highCut) {
        maxL = i;
        break;
      }
    }

    final span = math.max(1, maxL - minL);
    for (final p in out) {
      final r = (((p.r.toInt() - minL) * 255) / span).round().clamp(0, 255);
      final g = (((p.g.toInt() - minL) * 255) / span).round().clamp(0, 255);
      final b = (((p.b.toInt() - minL) * 255) / span).round().clamp(0, 255);
      p
        ..r = r
        ..g = g
        ..b = b;
    }
    return applyBrightnessContrast(out, brightness: 0.04, contrast: 0.14);
  }

  /// Otsu optimal thresholding: produces strictly 0 or 255 across all channels.
  static img.Image _applyBlackAndWhite(img.Image source) {
    final out = _applyGrayscale(source);
    final hist = List<int>.filled(256, 0);
    final total = out.width * out.height;
    if (total == 0) return out;

    var sumAll = 0.0;
    for (final p in out) {
      final l = p.r.toInt().clamp(0, 255);
      hist[l]++;
      sumAll += l;
    }

    var sumB = 0.0;
    var wB = 0;
    var maxVar = -1.0;
    var threshold = 128;

    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sumAll - sumB) / wF;
      final between = wB * wF * (mB - mF) * (mB - mF);
      if (between > maxVar) {
        maxVar = between;
        threshold = t;
      }
    }

    for (final p in out) {
      final v = p.r.toInt() >= threshold ? 255 : 0;
      p
        ..r = v
        ..g = v
        ..b = v;
    }
    return out;
  }

  /// Magic Color: boosts saturation and contrast and whitens paper background
  /// while keeping colored ink vivid.
  static img.Image _applyMagicColor(img.Image source) {
    final out = applyBrightnessContrast(
      source,
      brightness: 0.05,
      contrast: 0.28,
    );
    const satBoost = 1.38;
    for (final p in out) {
      final r = p.r.toDouble();
      final g = p.g.toDouble();
      final b = p.b.toDouble();
      final luma = 0.299 * r + 0.587 * g + 0.114 * b;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      // Near-neutral bright paper gets pushed cleanly toward white.
      if (luma > 185 && (maxC - minC) < 28) {
        final nr = (luma + (255 - luma) * 0.72).round().clamp(0, 255);
        p
          ..r = nr
          ..g = nr
          ..b = nr;
      } else {
        p
          ..r = (luma + (r - luma) * satBoost).round().clamp(0, 255)
          ..g = (luma + (g - luma) * satBoost).round().clamp(0, 255)
          ..b = (luma + (b - luma) * satBoost).round().clamp(0, 255);
      }
    }
    return out;
  }

  /// Remove Shadows: background normalization by dividing by a blurred copy,
  /// then mild contrast re-leveling.
  static img.Image _applyRemoveShadows(img.Image source) {
    final minDim = math.min(source.width, source.height);
    final radius = math.max(3, (minDim * 0.10).round().clamp(3, 24));
    final bg = img.gaussianBlur(source.clone(), radius: radius);
    final out = source.clone();
    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final bp = bg.getPixel(x, y);
        final nr = ((p.r * 245.0) / math.max(12.0, bp.r.toDouble()))
            .round()
            .clamp(0, 255);
        final ng = ((p.g * 245.0) / math.max(12.0, bp.g.toDouble()))
            .round()
            .clamp(0, 255);
        final nb = ((p.b * 245.0) / math.max(12.0, bp.b.toDouble()))
            .round()
            .clamp(0, 255);
        p
          ..r = nr
          ..g = ng
          ..b = nb;
      }
    }
    return applyBrightnessContrast(out, brightness: -0.02, contrast: 0.15);
  }

  /// Sharpen: unsharp mask tuned for crisp text edges.
  static img.Image _applySharpen(img.Image source) {
    final blurred = img.gaussianBlur(source.clone(), radius: 1);
    final out = source.clone();
    const amount = 1.45;
    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final bp = blurred.getPixel(x, y);
        p
          ..r = (p.r + amount * (p.r - bp.r)).round().clamp(0, 255)
          ..g = (p.g + amount * (p.g - bp.g)).round().clamp(0, 255)
          ..b = (p.b + amount * (p.b - bp.b)).round().clamp(0, 255);
      }
    }
    return out;
  }

  /// Whiteboard: background normalization + stronger contrast so ink stands out
  /// on a clean white background.
  static img.Image _applyWhiteboard(img.Image source) {
    final normalized = _applyRemoveShadows(source);
    final out = applyBrightnessContrast(
      normalized,
      brightness: 0.08,
      contrast: 0.45,
    );
    for (final p in out) {
      if (p.r > 225 && p.g > 225 && p.b > 225) {
        p
          ..r = 255
          ..g = 255
          ..b = 255;
      }
    }
    return out;
  }

  /// Receipt: adaptive local thresholding using an integral image with a small
  /// window so thin thermal-receipt text stays crisp.
  static img.Image _applyReceipt(img.Image source) {
    final gray = _applyGrayscale(source);
    final w = gray.width;
    final h = gray.height;
    if (w == 0 || h == 0) return gray;

    // 1-indexed prefix sum array for O(1) window mean queries.
    final stride = w + 1;
    final integral = Int32List((h + 1) * stride);
    for (var y = 0; y < h; y++) {
      var rowSum = 0;
      for (var x = 0; x < w; x++) {
        rowSum += gray.getPixel(x, y).r.toInt();
        integral[(y + 1) * stride + (x + 1)] =
            integral[y * stride + (x + 1)] + rowSum;
      }
    }

    final radius = math.max(3, (math.min(w, h) * 0.04).round().clamp(3, 12));
    const offset = 8;
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        final count = (y1 - y0 + 1) * (x1 - x0 + 1);
        final sum =
            integral[(y1 + 1) * stride + (x1 + 1)] -
            integral[y0 * stride + (x1 + 1)] -
            integral[(y1 + 1) * stride + x0] +
            integral[y0 * stride + x0];
        final mean = sum / count;
        final p = gray.getPixel(x, y);
        final v = p.r.toInt() < (mean - offset) ? 0 : 255;
        p
          ..r = v
          ..g = v
          ..b = v;
      }
    }
    return gray;
  }

  /// Warm: mild warm tone for photos of pages.
  static img.Image _applyWarm(img.Image source) {
    final out = source.clone();
    for (final p in out) {
      p
        ..r = (p.r * 1.09 + 6).round().clamp(0, 255)
        ..g = (p.g * 1.02).round().clamp(0, 255)
        ..b = (p.b * 0.88 - 4).round().clamp(0, 255);
    }
    return out;
  }

  static img.Image _downscaleIfNeeded(img.Image image, int maxEdgePx) {
    final longest = math.max(image.width, image.height);
    if (longest <= maxEdgePx) return image;
    return image.width >= image.height
        ? img.copyResize(
            image,
            width: maxEdgePx,
            interpolation: img.Interpolation.cubic,
          )
        : img.copyResize(
            image,
            height: maxEdgePx,
            interpolation: img.Interpolation.cubic,
          );
  }

  /// Shared linear brightness & contrast parameters used by both the GPU
  /// `ColorFilter.matrix` preview and the CPU/export pixel pipeline.
  static ({double scale, double offset}) brightnessContrastParams({
    required double brightness,
    required double contrast,
  }) {
    if (brightness.abs() <= 0.005 && contrast.abs() <= 0.005) {
      return (scale: 1.0, offset: 0.0);
    }
    final scale = 1.0 + contrast * 0.85;
    final offset = 128.0 * (1.0 - scale) + brightness * 90.0;
    return (scale: scale, offset: offset);
  }

  /// Returns a 4x5 row-major `ColorFilter.matrix` matching
  /// [applyBrightnessContrast] exactly.
  static List<double> brightnessContrastMatrix({
    required double brightness,
    required double contrast,
  }) {
    final p = brightnessContrastParams(
      brightness: brightness,
      contrast: contrast,
    );
    return <double>[
      p.scale,
      0,
      0,
      0,
      p.offset,
      0,
      p.scale,
      0,
      0,
      p.offset,
      0,
      0,
      p.scale,
      0,
      p.offset,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  /// Applies [scale] and [offset] from [brightnessContrastParams] to one
  /// 8-bit channel value.
  static int applyBrightnessContrastChannel(
    int channel, {
    required double scale,
    required double offset,
  }) {
    return (channel * scale + offset).round().clamp(0, 255);
  }

  static img.Image applyBrightnessContrast(
    img.Image source, {
    required double brightness,
    required double contrast,
  }) {
    final params = brightnessContrastParams(
      brightness: brightness,
      contrast: contrast,
    );
    if (params.scale == 1.0 && params.offset == 0.0) {
      return source;
    }
    final out = source.clone();
    for (final p in out) {
      final r = applyBrightnessContrastChannel(
        p.r.toInt(),
        scale: params.scale,
        offset: params.offset,
      );
      final g = applyBrightnessContrastChannel(
        p.g.toInt(),
        scale: params.scale,
        offset: params.offset,
      );
      final b = applyBrightnessContrastChannel(
        p.b.toInt(),
        scale: params.scale,
        offset: params.offset,
      );
      p
        ..r = r
        ..g = g
        ..b = b;
    }
    return out;
  }

  /// Computes target PDF page dimensions in points for [pageSize].
  static PdfPageFormat pdfFormatForImage({
    required int imageWidth,
    required int imageHeight,
    required PdfPageSize pageSize,
  }) {
    switch (pageSize) {
      case PdfPageSize.a4:
        return imageWidth > imageHeight
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
      case PdfPageSize.letter:
        return imageWidth > imageHeight
            ? PdfPageFormat.letter.landscape
            : PdfPageFormat.letter;
      case PdfPageSize.auto:
        final w = imageWidth.toDouble().clamp(72.0, 2000.0);
        final h = imageHeight.toDouble().clamp(72.0, 2000.0);
        const targetLong = 842.0; // A4-like scale in points
        final scale = targetLong / math.max(w, h);
        return PdfPageFormat(w * scale, h * scale);
    }
  }

  /// Builds a multi-page PDF from already-encoded image bytes, fitting each
  /// image inside its page while preserving aspect ratio (never stretching).
  static Future<Uint8List> buildPdf({
    required List<({Uint8List bytes, int width, int height})> pages,
    required PdfPageSize pageSize,
  }) {
    return Isolate.run(() async {
      final doc = pw.Document();
      for (final page in pages) {
        final format = pdfFormatForImage(
          imageWidth: page.width,
          imageHeight: page.height,
          pageSize: pageSize,
        );
        final margin = pageSize == PdfPageSize.auto ? 0.0 : 18.0;
        final memImg = pw.MemoryImage(page.bytes);
        doc.addPage(
          pw.Page(
            pageFormat: format,
            margin: pw.EdgeInsets.all(margin),
            build: (ctx) => pw.Center(
              child: pw.Image(memImg),
            ),
          ),
        );
      }
      return doc.save();
    });
  }

  static double _dist(img.Point a, img.Point b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}
