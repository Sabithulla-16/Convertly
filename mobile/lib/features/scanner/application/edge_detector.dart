import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:image/image.dart' as img;
import 'package:opencv_dart/opencv.dart' as cv;

/// Swappable document-boundary detector interface (runs on captured photos).
// ignore: one_member_abstracts, intentional swappable detector interface
abstract interface class EdgeDetector {
  /// Detects a document quadrilateral from an image file on disk.
  /// Always returns a valid [ScanQuad] (falling back to [ScanQuad.defaultInset]
  /// if no confident boundary is found or detection times out).
  Future<ScanQuad> detectFromFile(String imagePath);
}

/// Callback for running OpenCV contour detection on oriented RGB/PNG bytes.
typedef OpenCvQuadRunner = Future<ScanQuad?> Function(String imagePath);

/// Primary OpenCV-based edge detector with 6s isolate timeout and
/// multi-stage fallback: OpenCV -> [GradientEdgeDetector] -> [ScanQuad.defaultInset].
class OpenCvEdgeDetector implements EdgeDetector {
  OpenCvEdgeDetector({
    this.timeout = const Duration(seconds: 6),
    this.targetLongEdge = 900,
    EdgeDetector? fallbackDetector,
    OpenCvQuadRunner? openCvRunner,
  }) : _fallback = fallbackDetector ?? const GradientEdgeDetector(),
       _openCvRunner = openCvRunner;

  final Duration timeout;
  final int targetLongEdge;
  final EdgeDetector _fallback;
  final OpenCvQuadRunner? _openCvRunner;

  @override
  Future<ScanQuad> detectFromFile(String imagePath) async {
    try {
      final openCvResult =
          await (_openCvRunner != null
                  ? _openCvRunner(imagePath)
                  : Isolate.run(
                      () => _detectWithOpenCv(imagePath, targetLongEdge),
                    ))
              .timeout(timeout);
      if (openCvResult != null && openCvResult.isValidConvex(minArea: 0.10)) {
        return openCvResult;
      }
    } on Object {
      // Fall through to GradientEdgeDetector on timeout, FFI load error, or decode error.
    }

    try {
      return await _fallback.detectFromFile(imagePath).timeout(timeout);
    } on Object {
      return ScanQuad.defaultInset;
    }
  }

  static ScanQuad? _detectWithOpenCv(String imagePath, int targetLongEdge) {
    final file = File(imagePath);
    if (!file.existsSync()) return null;
    final rawBytes = file.readAsBytesSync();
    if (rawBytes.isEmpty) return null;

    // Decode and bake EXIF orientation consistently before OpenCV processing.
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final oriented = img.bakeOrientation(decoded);

    final longest = math.max(oriented.width, oriented.height);
    final scaled = longest > targetLongEdge
        ? (oriented.width >= oriented.height
              ? img.copyResize(oriented, width: targetLongEdge)
              : img.copyResize(oriented, height: targetLongEdge))
        : oriented;

    final pngBytes = Uint8List.fromList(img.encodePng(scaled));
    final mat = cv.imdecode(pngBytes, cv.IMREAD_COLOR);
    if (mat.isEmpty) {
      mat.dispose();
      return null;
    }

    cv.Mat? gray;
    cv.Mat? blurred;
    cv.Mat? edges;
    cv.Mat? kernel;
    cv.Mat? dilated;
    cv.VecVecPoint? contours;
    cv.VecVec4i? hierarchy;

    try {
      gray = cv.cvtColor(mat, cv.COLOR_BGR2GRAY);
      blurred = cv.gaussianBlur(gray, (5, 5), 0);
      edges = cv.canny(blurred, 50, 150);
      kernel = cv.Mat.ones(3, 3, cv.MatType.CV_8UC1);
      dilated = cv.dilate(edges, kernel);

      final (foundContours, foundHierarchy) = cv.findContours(
        dilated,
        cv.RETR_LIST,
        cv.CHAIN_APPROX_SIMPLE,
      );
      contours = foundContours;
      hierarchy = foundHierarchy;

      final imageArea = (mat.cols * mat.rows).toDouble();
      if (imageArea <= 0) return null;

      double bestArea = 0;
      ScanQuad? bestQuad;

      for (var i = 0; i < contours.length; i++) {
        final contour = contours[i];
        final area = cv.contourArea(contour);
        if (area < imageArea * 0.12 || area > imageArea * 0.96) continue;
        if (area <= bestArea) continue;

        final peri = cv.arcLength(contour, true);
        final approx = cv.approxPolyDP(contour, 0.02 * peri, true);
        try {
          if (approx.length == 4) {
            final pts = <ScanPoint>[];
            for (var j = 0; j < 4; j++) {
              final pt = approx[j];
              pts.add(
                ScanPoint(
                  (pt.x / mat.cols).clamp(0.0, 1.0),
                  (pt.y / mat.rows).clamp(0.0, 1.0),
                ),
              );
            }
            final ordered = ScanQuad.orderCorners(pts);
            if (ordered.isValidConvex(minArea: 0.12)) {
              bestArea = area;
              bestQuad = ordered;
            }
          }
        } finally {
          approx.dispose();
        }
      }

      return bestQuad;
    } finally {
      hierarchy?.dispose();
      contours?.dispose();
      dilated?.dispose();
      kernel?.dispose();
      edges?.dispose();
      blurred?.dispose();
      gray?.dispose();
      mat.dispose();
    }
  }
}

/// Lightweight pure-Dart gradient-projection document detector used as fallback.
class GradientEdgeDetector implements EdgeDetector {
  const GradientEdgeDetector({this.analysisWidth = 160});

  final int analysisWidth;

  @override
  Future<ScanQuad> detectFromFile(String imagePath) async {
    try {
      final result = await Isolate.run(() {
        final file = File(imagePath);
        if (!file.existsSync()) return null;
        final decoded = img.decodeImage(file.readAsBytesSync());
        if (decoded == null) return null;
        final oriented = img.bakeOrientation(decoded);
        final targetW = math.min(analysisWidth, oriented.width);
        final resized = img.copyResize(oriented, width: targetW);
        final w = resized.width;
        final h = resized.height;
        final luma = Uint8List(w * h);
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final p = resized.getPixel(x, y);
            luma[y * w + x] =
                ((p.r.toInt() * 77 + p.g.toInt() * 150 + p.b.toInt() * 29) >> 8)
                    .clamp(0, 255);
          }
        }
        return detectFromLuma(luma, w, h);
      });
      return result ?? ScanQuad.defaultInset;
    } on Object {
      return ScanQuad.defaultInset;
    }
  }

  /// Pure-Dart luma gradient projection helper for fallback & unit testing.
  ScanQuad? detectFromLuma(Uint8List luma, int width, int height) {
    if (width < 24 || height < 24 || luma.length < width * height) {
      return null;
    }

    final rowEnergy = Float64List(height);
    final colEnergy = Float64List(width);
    var totalEnergy = 0.0;

    for (var y = 1; y < height - 1; y++) {
      final rowOffset = y * width;
      for (var x = 1; x < width - 1; x++) {
        final idx = rowOffset + x;
        final gx = (luma[idx + 1] - luma[idx - 1]).abs();
        final gy = (luma[idx + width] - luma[idx - width]).abs();
        final mag = gx + gy;
        if (mag > 28) {
          rowEnergy[y] += gy;
          colEnergy[x] += gx;
          totalEnergy += mag;
        }
      }
    }

    final avgEnergy = totalEnergy / (width * height);
    if (avgEnergy < 2.2) {
      return null;
    }

    final top = _peakIndex(rowEnergy, 2, (height * 0.42).round());
    final bottom = _peakIndex(rowEnergy, (height * 0.58).round(), height - 3);
    final left = _peakIndex(colEnergy, 2, (width * 0.42).round());
    final right = _peakIndex(colEnergy, (width * 0.58).round(), width - 3);

    if (top == null || bottom == null || left == null || right == null) {
      return null;
    }

    final normL = (left / width).clamp(0.02, 0.45);
    final normR = (right / width).clamp(0.55, 0.98);
    final normT = (top / height).clamp(0.02, 0.45);
    final normB = (bottom / height).clamp(0.55, 0.98);

    final quad = ScanQuad(
      topLeft: ScanPoint(normL, normT),
      topRight: ScanPoint(normR, normT),
      bottomRight: ScanPoint(normR, normB),
      bottomLeft: ScanPoint(normL, normB),
    );

    final area = quad.area;
    if (area < 0.14 || area > 0.94 || !quad.isValidConvex()) {
      return null;
    }
    return quad;
  }

  int? _peakIndex(Float64List arr, int start, int end) {
    if (end <= start) return null;
    var bestIdx = -1;
    var bestVal = 0.0;
    var sum = 0.0;
    for (var i = start; i <= end; i++) {
      final v = arr[i];
      sum += v;
      if (v > bestVal) {
        bestVal = v;
        bestIdx = i;
      }
    }
    final mean = sum / (end - start + 1);
    if (bestIdx < 0 || bestVal < mean * 1.45 || bestVal <= 0) {
      return null;
    }
    return bestIdx;
  }
}
