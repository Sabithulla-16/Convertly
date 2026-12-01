import 'dart:math' as math;

import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:flutter/foundation.dart';

/// Constants and presets for the on-device Document Scanner.
abstract final class ScanLimits {
  static const int maxPages = 30;
  static const int proxyMaxEdgePx = 1200;
  static const int thumbMaxEdgePx = 240;

  static const int smallMaxEdgePx = 1600;
  static const int smallJpegQuality = 70;

  static const int balancedMaxEdgePx = 2200;
  static const int balancedJpegQuality = 82;

  static const int highMaxEdgePx = 3000;
  static const int highJpegQuality = 92;
}

enum ScanQualityPreset {
  small(
    label: 'Small',
    maxEdgePx: ScanLimits.smallMaxEdgePx,
    jpegQuality: ScanLimits.smallJpegQuality,
  ),
  balanced(
    label: 'Balanced',
    maxEdgePx: ScanLimits.balancedMaxEdgePx,
    jpegQuality: ScanLimits.balancedJpegQuality,
  ),
  high(
    label: 'High',
    maxEdgePx: ScanLimits.highMaxEdgePx,
    jpegQuality: ScanLimits.highJpegQuality,
  )
  ;

  const ScanQualityPreset({
    required this.label,
    required this.maxEdgePx,
    required this.jpegQuality,
  });

  final String label;
  final int maxEdgePx;
  final int jpegQuality;
}

enum PdfPageSize {
  auto(label: 'Auto'),
  a4(label: 'A4'),
  letter(label: 'Letter')
  ;

  const PdfPageSize({required this.label});

  final String label;
}

enum ScanExportFormat {
  pdf(label: 'PDF', extension: 'pdf', mimeType: 'application/pdf'),
  jpg(label: 'JPG', extension: 'jpg', mimeType: 'image/jpeg'),
  png(label: 'PNG', extension: 'png', mimeType: 'image/png')
  ;

  const ScanExportFormat({
    required this.label,
    required this.extension,
    required this.mimeType,
  });

  final String label;
  final String extension;
  final String mimeType;
}

enum ScanFilter {
  original(label: 'Original'),
  autoEnhance(label: 'Auto Enhance'),
  magicColor(label: 'Magic Color'),
  removeShadows(label: 'Remove Shadows'),
  sharpen(label: 'Sharpen'),
  whiteboard(label: 'Whiteboard'),
  receipt(label: 'Receipt'),
  warm(label: 'Warm'),
  blackAndWhite(label: 'B&W'),
  grayscale(label: 'Grayscale')
  ;

  const ScanFilter({required this.label});

  final String label;
}

/// Normalized `[0..1]` coordinate inside an image.
@immutable
class ScanPoint {
  const ScanPoint(this.x, this.y);

  final double x;
  final double y;

  ScanPoint clampToUnit() => ScanPoint(
    x.clamp(0.0, 1.0),
    y.clamp(0.0, 1.0),
  );

  double distanceTo(ScanPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      other is ScanPoint &&
      (x - other.x).abs() < 1e-6 &&
      (y - other.y).abs() < 1e-6;

  @override
  int get hashCode => Object.hash(x.toStringAsFixed(5), y.toStringAsFixed(5));
}

/// Quadrilateral crop boundary in normalized `[0..1]` coordinates:
/// topLeft -> topRight -> bottomRight -> bottomLeft.
@immutable
class ScanQuad {
  const ScanQuad({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Orders 4 arbitrary points into (topLeft, topRight, bottomRight, bottomLeft).
  factory ScanQuad.orderCorners(List<ScanPoint> pts) {
    assert(pts.length == 4, 'ScanQuad.orderCorners requires exactly 4 points');
    final sortedBySum = List<ScanPoint>.from(pts)
      ..sort((a, b) => (a.x + a.y).compareTo(b.x + b.y));
    final topLeft = sortedBySum.first;
    final bottomRight = sortedBySum.last;

    final remaining = sortedBySum.sublist(1, 3)
      ..sort((a, b) => (a.y - a.x).compareTo(b.y - b.x));
    final topRight = remaining.first;
    final bottomLeft = remaining.last;

    return ScanQuad(
      topLeft: topLeft,
      topRight: topRight,
      bottomRight: bottomRight,
      bottomLeft: bottomLeft,
    ).clampToUnit();
  }

  static const ScanQuad fullImage = ScanQuad(
    topLeft: ScanPoint(0, 0),
    topRight: ScanPoint(1, 0),
    bottomRight: ScanPoint(1, 1),
    bottomLeft: ScanPoint(0, 1),
  );

  /// Fallback crop with a subtle 4% inset when no document edges are found.
  static const ScanQuad defaultInset = ScanQuad(
    topLeft: ScanPoint(0.04, 0.04),
    topRight: ScanPoint(0.96, 0.04),
    bottomRight: ScanPoint(0.96, 0.96),
    bottomLeft: ScanPoint(0.04, 0.96),
  );

  final ScanPoint topLeft;
  final ScanPoint topRight;
  final ScanPoint bottomRight;
  final ScanPoint bottomLeft;

  List<ScanPoint> get points => [topLeft, topRight, bottomRight, bottomLeft];

  ScanQuad clampToUnit() => ScanQuad(
    topLeft: topLeft.clampToUnit(),
    topRight: topRight.clampToUnit(),
    bottomRight: bottomRight.clampToUnit(),
    bottomLeft: bottomLeft.clampToUnit(),
  );

  /// Returns `true` when the four corners form a non-degenerate convex quad
  /// with minimum edge/area bounds so tiny or self-intersecting crops are rejected.
  bool isValidConvex({double minArea = 0.01}) {
    final pts = points;
    var sign = 0;
    for (var i = 0; i < 4; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % 4];
      final c = pts[(i + 2) % 4];
      final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cross.abs() < 1e-6) return false;
      final s = cross > 0 ? 1 : -1;
      if (sign == 0) {
        sign = s;
      } else if (sign != s) {
        return false;
      }
    }
    return area >= minArea;
  }

  double get area {
    final pts = points;
    var sum = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % 4];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum.abs() * 0.5;
  }

  @override
  bool operator ==(Object other) =>
      other is ScanQuad &&
      topLeft == other.topLeft &&
      topRight == other.topRight &&
      bottomRight == other.bottomRight &&
      bottomLeft == other.bottomLeft;

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);
}

/// Non-destructive edit parameters for a single scanned page.
@immutable
class PageEdit {
  const PageEdit({
    this.corners = ScanQuad.fullImage,
    this.rotationQuarterTurns = 0,
    this.filter = ScanFilter.autoEnhance,
    this.brightness = 0.0,
    this.contrast = 0.0,
    this.isAutoCrop = true,
  });

  final ScanQuad corners;
  final int rotationQuarterTurns;
  final ScanFilter filter;
  final double brightness;
  final double contrast;
  final bool isAutoCrop;

  PageEdit copyWith({
    ScanQuad? corners,
    int? rotationQuarterTurns,
    ScanFilter? filter,
    double? brightness,
    double? contrast,
    bool? isAutoCrop,
  }) {
    return PageEdit(
      corners: corners ?? this.corners,
      rotationQuarterTurns:
          (rotationQuarterTurns ?? this.rotationQuarterTurns) % 4,
      filter: filter ?? this.filter,
      brightness: (brightness ?? this.brightness).clamp(-1.0, 1.0),
      contrast: (contrast ?? this.contrast).clamp(-1.0, 1.0),
      isAutoCrop: isAutoCrop ?? this.isAutoCrop,
    );
  }

  /// Applies appearance settings (`filter`, `brightness`, `contrast`, `rotation`)
  /// while preserving this page's own crop `corners`.
  PageEdit applyAppearanceFrom(PageEdit source) {
    return copyWith(
      filter: source.filter,
      brightness: source.brightness,
      contrast: source.contrast,
      rotationQuarterTurns: source.rotationQuarterTurns,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PageEdit &&
      corners == other.corners &&
      rotationQuarterTurns == other.rotationQuarterTurns &&
      filter == other.filter &&
      (brightness - other.brightness).abs() < 1e-6 &&
      (contrast - other.contrast).abs() < 1e-6 &&
      isAutoCrop == other.isAutoCrop;

  @override
  int get hashCode => Object.hash(
    corners,
    rotationQuarterTurns,
    filter,
    brightness.toStringAsFixed(3),
    contrast.toStringAsFixed(3),
    isAutoCrop,
  );
}

@immutable
class ScanPage {
  const ScanPage({
    required this.id,
    required this.originalPath,
    required this.proxyPath,
    required this.thumbPath,
    required this.width,
    required this.height,
    this.autoDetectedQuad,
    this.edit = const PageEdit(),
    this.editRevision = 0,
    this.editedPreviewPath,
  });

  final String id;
  final String originalPath;
  final String proxyPath;
  final String thumbPath;
  final int width;
  final int height;
  final ScanQuad? autoDetectedQuad;
  final PageEdit edit;
  final int editRevision;
  final String? editedPreviewPath;

  String get displayPreviewPath => editedPreviewPath ?? proxyPath;

  double get aspectRatio => height > 0 ? width / height : 3 / 4;

  ScanPage copyWith({
    String? originalPath,
    String? proxyPath,
    String? thumbPath,
    int? width,
    int? height,
    ScanQuad? autoDetectedQuad,
    PageEdit? edit,
    int? editRevision,
    String? editedPreviewPath,
  }) {
    return ScanPage(
      id: id,
      originalPath: originalPath ?? this.originalPath,
      proxyPath: proxyPath ?? this.proxyPath,
      thumbPath: thumbPath ?? this.thumbPath,
      width: width ?? this.width,
      height: height ?? this.height,
      autoDetectedQuad: autoDetectedQuad ?? this.autoDetectedQuad,
      edit: edit ?? this.edit,
      editRevision: editRevision ?? this.editRevision,
      editedPreviewPath: editedPreviewPath ?? this.editedPreviewPath,
    );
  }
}

@immutable
class ScanSession {
  const ScanSession({
    required this.sessionId,
    required this.tempDirPath,
    this.pages = const [],
    this.maxPages = ScanLimits.maxPages,
  });

  final String sessionId;
  final String tempDirPath;
  final List<ScanPage> pages;
  final int maxPages;

  bool get isEmpty => pages.isEmpty;
  bool get isFull => pages.length >= maxPages;
  int get pageCount => pages.length;
  int get remainingSlots => math.max(0, maxPages - pages.length);

  ScanPage? pageById(String id) {
    for (final p in pages) {
      if (p.id == id) return p;
    }
    return null;
  }

  ScanSession copyWith({List<ScanPage>? pages}) {
    return ScanSession(
      sessionId: sessionId,
      tempDirPath: tempDirPath,
      pages: pages ?? this.pages,
      maxPages: maxPages,
    );
  }
}

@immutable
class ExportOptions {
  const ExportOptions({
    required this.name,
    this.format = ScanExportFormat.pdf,
    this.quality = ScanQualityPreset.balanced,
    this.pageSize = PdfPageSize.auto,
  });

  final String name;
  final ScanExportFormat format;
  final ScanQualityPreset quality;
  final PdfPageSize pageSize;

  static String defaultNameForDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return 'Scan $y-$m-$d';
  }

  ExportOptions copyWith({
    String? name,
    ScanExportFormat? format,
    ScanQualityPreset? quality,
    PdfPageSize? pageSize,
  }) {
    return ExportOptions(
      name: name ?? this.name,
      format: format ?? this.format,
      quality: quality ?? this.quality,
      pageSize: pageSize ?? this.pageSize,
    );
  }
}

/// Sealed session state for the Document Scanner.
sealed class ScannerSessionState {
  const ScannerSessionState();
}

final class ScannerSessionIdle extends ScannerSessionState {
  const ScannerSessionIdle();
}

final class ScannerSessionActive extends ScannerSessionState {
  const ScannerSessionActive({
    required this.session,
    this.selectedPageIndex = 0,
    this.isProcessingPage = false,
    this.limitWarning,
  });

  final ScanSession session;
  final int selectedPageIndex;
  final bool isProcessingPage;
  final String? limitWarning;

  ScanPage? get selectedPage {
    if (session.pages.isEmpty) return null;
    final idx = selectedPageIndex.clamp(0, session.pages.length - 1);
    return session.pages[idx];
  }
}

/// Sealed export state for Screen 4 (Save and Export) and Screen 5 (Export Success).
sealed class ScanExportState {
  const ScanExportState();
}

final class ScanExportIdle extends ScanExportState {
  const ScanExportIdle();
}

final class ScanExportInProgress extends ScanExportState {
  const ScanExportInProgress({
    required this.currentPage,
    required this.totalPages,
  });

  final int currentPage;
  final int totalPages;

  double get fraction =>
      totalPages > 0 ? (currentPage / totalPages).clamp(0, 1) : 0;
}

final class ScanExportSuccess extends ScanExportState {
  const ScanExportSuccess({
    required this.savedFiles,
    required this.format,
    required this.pageCount,
    required this.displayName,
  });

  final List<SavedFile> savedFiles;
  final ScanExportFormat format;
  final int pageCount;
  final String displayName;

  int get totalBytes =>
      savedFiles.fold<int>(0, (sum, file) => sum + file.sizeBytes);
}

final class ScanExportFailure extends ScanExportState {
  const ScanExportFailure({
    required this.friendlyMessage,
    required this.nextAction,
    this.canReduceQuality = false,
  });

  final String friendlyMessage;
  final String nextAction;
  final bool canReduceQuality;
}

final class ScanExportCancelled extends ScanExportState {
  const ScanExportCancelled();
}
