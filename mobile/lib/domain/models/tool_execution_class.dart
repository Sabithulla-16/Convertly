import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:flutter/foundation.dart';

/// Execution classification for every conversion pair or tool operation.
enum ToolExecutionClass {
  /// Class A: runs on-device offline; never uploaded even when online.
  local,

  /// Class B: runs on the remote backend only (Office, Pandoc, etc.).
  serverOnly,

  /// Class C: runs locally with a quality caveat; policy-controlled.
  localWithCaveat,
}

/// Routing policy for Class C (`localWithCaveat`) tools.
enum ClassCPolicy {
  preferLocal,
  preferServer,
  localWithServerRetry,
}

/// Typed metadata for a locally-executable conversion pair or tool operation.
@immutable
class LocalToolCapability {
  const LocalToolCapability({
    required this.sourceFormat,
    required this.targetFormat,
    required this.executionClass,
    this.action,
    this.maxFileSizeMb = 50,
    this.maxTotalSizeMb = 100,
    this.maxPages = 200,
    this.maxImages = 25,
  });

  final String sourceFormat;
  final String targetFormat;
  final ToolExecutionClass executionClass;
  final String? action;
  final int maxFileSizeMb;
  final int maxTotalSizeMb;
  final int maxPages;
  final int maxImages;

  String get key => action != null && action!.isNotEmpty
      ? 'op:$action:$sourceFormat->$targetFormat'
      : '$sourceFormat->$targetFormat';

  FormatPair toFormatPair() => FormatPair(
    source: sourceFormat,
    target: targetFormat,
    converter: 'local_${executionClass.name}',
    maxSizeMb: maxFileSizeMb,
  );
}

/// Typed local capability metadata map for all Class A (and Class C) tools.
abstract final class LocalCapabilitiesCatalog {
  static const List<String> _dataFormats = [
    'csv',
    'json',
    'xml',
    'yaml',
    'yml',
  ];

  static const List<String> _rasterImageFormats = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'tiff',
    'ico',
  ];

  static final List<LocalToolCapability> all = _buildCatalog();

  static final Map<String, LocalToolCapability> _byKey = {
    for (final cap in all) cap.key: cap,
  };

  static List<LocalToolCapability> _buildCatalog() {
    final items = <LocalToolCapability>[];

    // Data formats (JSON, CSV, XML, YAML, YML) — Class A
    for (final src in _dataFormats) {
      for (final dst in _dataFormats) {
        if (src == dst) continue;
        items.add(
          LocalToolCapability(
            sourceFormat: src,
            targetFormat: dst,
            executionClass: ToolExecutionClass.local,
            maxFileSizeMb: 25,
          ),
        );
      }
    }

    // Raster image cross-conversions — Class A
    for (final src in _rasterImageFormats) {
      for (final dst in _rasterImageFormats) {
        if (src == dst) continue;
        items.add(
          LocalToolCapability(
            sourceFormat: src,
            targetFormat: dst,
            executionClass: ToolExecutionClass.local,
            maxFileSizeMb: 30,
          ),
        );
      }
      // Single image -> PDF — Class A
      items.add(
        LocalToolCapability(
          sourceFormat: src,
          targetFormat: 'pdf',
          executionClass: ToolExecutionClass.local,
          maxFileSizeMb: 30,
          maxTotalSizeMb: 80,
        ),
      );
    }

    // SVG -> PNG only when server tools are enabled (no local SVG rasterizer).
    if (AppConfig.serverToolsEnabled) {
      items.add(
        const LocalToolCapability(
          sourceFormat: 'svg',
          targetFormat: 'png',
          executionClass: ToolExecutionClass.local,
          maxFileSizeMb: 15,
        ),
      );
    }

    // PDF operations — Class A
    items.addAll([
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        action: 'merge',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'zip',
        action: 'split',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        action: 'extract',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        action: 'rotate',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        action: 'protect',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        action: 'unlock',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'jpg',
        action: 'images',
        executionClass: ToolExecutionClass.local,
        maxPages: 50,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'png',
        action: 'images',
        executionClass: ToolExecutionClass.local,
        maxPages: 50,
      ),
      const LocalToolCapability(
        sourceFormat: 'pdf',
        targetFormat: 'txt',
        executionClass: ToolExecutionClass.local,
        maxPages: 300,
      ),
      if (AppConfig.serverToolsEnabled)
        const LocalToolCapability(
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          action: 'compress',
          executionClass: ToolExecutionClass.localWithCaveat,
        ),
      // XLSX <-> CSV, Markdown -> HTML, TXT/HTML -> PDF
      const LocalToolCapability(
        sourceFormat: 'xlsx',
        targetFormat: 'csv',
        executionClass: ToolExecutionClass.local,
        maxFileSizeMb: 25,
      ),
      const LocalToolCapability(
        sourceFormat: 'csv',
        targetFormat: 'xlsx',
        executionClass: ToolExecutionClass.local,
        maxFileSizeMb: 25,
      ),
      const LocalToolCapability(
        sourceFormat: 'md',
        targetFormat: 'html',
        executionClass: ToolExecutionClass.local,
        maxFileSizeMb: 15,
      ),
      const LocalToolCapability(
        sourceFormat: 'txt',
        targetFormat: 'pdf',
        executionClass: ToolExecutionClass.local,
        maxFileSizeMb: 15,
      ),
      const LocalToolCapability(
        sourceFormat: 'html',
        targetFormat: 'pdf',
        executionClass: ToolExecutionClass.localWithCaveat,
        maxFileSizeMb: 15,
        maxPages: 100,
      ),
    ]);

    return List.unmodifiable(items);
  }

  static String _normalize(String value) =>
      value.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');

  static LocalToolCapability? find(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    final src = _normalize(sourceFormat);
    final dst = _normalize(targetFormat);
    if (action != null && action.isNotEmpty) {
      final opKey = 'op:${action.trim().toLowerCase()}:$src->$dst';
      final exact = _byKey[opKey];
      if (exact != null) return exact;
    }
    return _byKey['$src->$dst'];
  }

  static ToolExecutionClass executionClassFor(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    final cap = find(sourceFormat, targetFormat, action: action);
    if (cap != null) return cap.executionClass;
    return ToolExecutionClass.serverOnly;
  }

  static List<FormatPair> toFormatPairs() {
    final seen = <String>{};
    final pairs = <FormatPair>[];
    for (final cap in all) {
      if (cap.action != null && cap.action != 'images') continue;
      final key = '${cap.sourceFormat}->${cap.targetFormat}';
      if (seen.add(key)) {
        pairs.add(cap.toFormatPair());
      }
    }
    return List.unmodifiable(pairs);
  }
}
