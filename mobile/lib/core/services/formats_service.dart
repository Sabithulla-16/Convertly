import 'dart:convert';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/constants/app_limits.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/data/dtos/formats_dto.dart';
import 'package:convertly_mobile/data/repositories/formats_repository.dart';
import 'package:convertly_mobile/domain/models/bundled_formats_snapshot.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fetches, caches (memory + disk), and queries supported conversion formats.
class FormatsService {
  FormatsService({
    required FormatsRepository repository,
    required SharedPreferences prefs,
  }) : _repository = repository,
       _prefs = prefs;

  static const String _cacheKey = 'cached_formats_v1';

  final FormatsRepository _repository;
  final SharedPreferences _prefs;

  FormatsCatalog? _memoryCache;
  int _overallMaxFileSizeMb = AppLimits.defaultMaxFileSizeMb;

  FormatsCatalog? get currentCatalog => _memoryCache;

  int get overallMaxFileSizeMb => _overallMaxFileSizeMb;

  void updateOverallMaxFileSizeMb(int maxMb) {
    if (maxMb > 0) {
      _overallMaxFileSizeMb = maxMb;
    }
  }

  bool get hasCachedCatalog =>
      _memoryCache != null || _prefs.containsKey(_cacheKey);

  /// Loads cached formats from disk into memory without hitting the network.
  FormatsCatalog? loadFromDisk() {
    if (!AppConfig.serverToolsEnabled) {
      return _memoryCache ??= BundledFormatsSnapshot.build();
    }
    if (_memoryCache != null) return _memoryCache;
    final raw = _prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      final catalog = FormatsResponseDto.fromJson(decoded).toDomain();
      _memoryCache = catalog;
      return catalog;
    } on Object catch (_) {
      return null;
    }
  }

  /// Loads cached formats from disk, or falls back to the bundled matrix
  /// snapshot when no cache exists (e.g. very first offline launch).
  FormatsCatalog loadFromDiskOrSnapshot() {
    final cached = loadFromDisk();
    if (cached != null) return cached;
    final snapshot = BundledFormatsSnapshot.build();
    _memoryCache = snapshot;
    return snapshot;
  }

  /// Combines [serverCatalog] with the typed local Class A capability map so
  /// all on-device tools are always present and nothing unsupported is shown.
  FormatsCatalog mergeWithLocalCapabilities(FormatsCatalog serverCatalog) {
    final seen = <String>{};
    final mergedPairs = <FormatPair>[];

    for (final localPair in LocalCapabilitiesCatalog.toFormatPairs()) {
      final key = '${localPair.source}->${localPair.target}';
      if (seen.add(key)) {
        mergedPairs.add(localPair);
      }
    }

    for (final pair in serverCatalog.pairs) {
      final key = '${pair.source}->${pair.target}';
      if (seen.add(key)) {
        mergedPairs.add(pair);
      }
    }

    final bySource = <String, List<String>>{};
    for (final pair in mergedPairs) {
      bySource.putIfAbsent(pair.source, () => <String>[]).add(pair.target);
    }

    return FormatsCatalog(
      totalPairs: mergedPairs.length,
      pairs: List.unmodifiable(mergedPairs),
      bySource: bySource.map(
        (key, value) => MapEntry(key, List.unmodifiable(value)),
      ),
      isSnapshot: serverCatalog.isSnapshot,
    );
  }

  /// Fetches `/formats` from the backend and updates memory + disk cache.
  Future<FormatsCatalog> refresh() async {
    if (!AppConfig.serverToolsEnabled) {
      return loadFromDiskOrSnapshot();
    }
    final catalog = await _repository.fetchFormats();
    _memoryCache = catalog;
    final dto = FormatsResponseDto(
      totalPairs: catalog.totalPairs,
      pairs: catalog.pairs
          .map(
            (p) => FormatPairDto(
              source: p.source,
              target: p.target,
              converter: p.converter,
              bestEffort: p.bestEffort ? true : null,
              maxSizeMb: p.maxSizeMb,
            ),
          )
          .toList(),
      bySource: catalog.bySource,
    );
    await _prefs.setString(_cacheKey, jsonEncode(dto.toJson()));
    return catalog;
  }

  /// Returns supported output formats for [source], normalized to lowercase.
  List<String> targetsFor(String source) {
    final catalog = _memoryCache ?? loadFromDisk();
    if (catalog == null) return const [];
    final key = source.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    final direct = catalog.bySource[key];
    if (direct != null) {
      return direct.map((e) => e.toLowerCase()).toList();
    }
    return catalog.pairs
        .where((p) => p.source == key)
        .map((p) => p.target)
        .toSet()
        .toList();
  }

  /// Returns whether `(source -> target)` is supported by the backend.
  bool isSupported(String source, String target) {
    final dst = target.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    return targetsFor(source).contains(dst);
  }

  /// Returns whether `(source -> target)` is marked best-effort (optional flag).
  bool isBestEffort(String source, String target) {
    final catalog = _memoryCache ?? loadFromDisk();
    if (catalog == null) return false;
    final src = source.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    final dst = target.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    for (final pair in catalog.pairs) {
      if (pair.source == src && pair.target == dst) {
        return pair.bestEffort;
      }
    }
    return false;
  }

  /// Maps a format extension to its UI category.
  FormatCategory categoryOf(String format) {
    final ext = format.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    if (ext == 'pdf') return FormatCategory.pdf;
    if (const {
      'jpg',
      'jpeg',
      'png',
      'webp',
      'gif',
      'tiff',
      'tif',
      'bmp',
      'heic',
      'heif',
      'ico',
      'svg',
    }.contains(ext)) {
      return FormatCategory.image;
    }
    if (AppLimits.officeExtensions.contains(ext)) {
      return FormatCategory.office;
    }
    if (const {
      'csv',
      'json',
      'xml',
      'yaml',
      'yml',
      'tsv',
      'toml',
    }.contains(ext)) {
      return FormatCategory.data;
    }
    if (const {
      'txt',
      'md',
      'markdown',
      'html',
      'htm',
      'rtf',
      'epub',
    }.contains(ext)) {
      return FormatCategory.text;
    }
    return FormatCategory.other;
  }

  /// Returns the effective byte limit for [format], preferring backend values if present.
  int limitsFor(String format) {
    final ext = format.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    final catalog = _memoryCache ?? loadFromDisk();
    if (catalog != null) {
      final pairLimits = catalog.pairs
          .where((p) => p.source == ext && p.maxSizeMb != null)
          .map((p) => p.maxSizeMb!)
          .toList();
      if (pairLimits.isNotEmpty) {
        return pairLimits.first * 1024 * 1024;
      }
    }
    return AppLimits.maxBytesForExtension(
      ext,
      overallMaxMb: _overallMaxFileSizeMb,
    );
  }

  /// Returns all unique supported source formats.
  List<String> allSourceFormats() {
    final catalog = _memoryCache ?? loadFromDisk();
    if (catalog == null) return const [];
    return catalog.bySource.keys.map((e) => e.toUpperCase()).toList()..sort();
  }
}
