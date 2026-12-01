import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/file_saver_io.dart'
    if (dart.library.js_interop) 'package:convertly_mobile/core/services/file_saver_web.dart'
    as platform;
import 'package:convertly_mobile/core/utils/file_format_utils.dart';

/// Metadata for a file persisted to a user-visible location on the device.
class SavedFile {
  const SavedFile({
    required this.displayLocation,
    required this.uri,
    required this.name,
    required this.sizeBytes,
  });

  /// Human-readable folder location, e.g. `Downloads/Convertly` or `Files > Convertly`.
  final String displayLocation;

  /// Platform URI (`content://...` on Android 10+) or file system path.
  final String uri;

  /// Final sanitized filename (including any collision suffix such as ` (1)`).
  final String name;

  /// Actual saved size in bytes.
  final int sizeBytes;

  /// Short confirmation line shown in the UI using the existing text style.
  String get feedbackMessage => displayLocation.startsWith('Files')
      ? 'Saved in $displayLocation'
      : 'Saved to $displayLocation';
}

/// Platform abstraction for saving, opening, and sharing files.
abstract interface class FileSaverPlatform {
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  });

  Future<void> openFile({
    required String uri,
    String? mimeType,
  });

  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  });
}

/// Shared service for saving converted, downloaded, and scanned files into
/// the user-visible `Convertly` folder.
abstract interface class FileSaver {
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  });

  Future<List<SavedFile>> saveMultipleFiles({
    required List<String> tempFilePaths,
    required String baseDisplayName,
    required String extension,
    required String mimeType,
  });

  Future<void> openFile(SavedFile savedFile, {String? mimeType});

  Future<void> shareFile(SavedFile savedFile, {String? mimeType});
}

/// Default [FileSaver] implementation backed by [FileSaverPlatform].
class DeviceFileSaver implements FileSaver {
  DeviceFileSaver({FileSaverPlatform? platformAdapter})
    : _platform = platformAdapter ?? platform.createFileSaverPlatform();

  final FileSaverPlatform _platform;

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    final sanitized = sanitizeFileName(displayName);
    final effectiveMime = mimeType.trim().isEmpty
        ? mimeTypeForFilename(sanitized)
        : mimeType.trim();

    if (!_isWebPath(tempFilePath)) {
      final source = File(tempFilePath);
      if (!source.existsSync()) {
        throw const LocalUnreadableFileError();
      }
    }

    return _platform.saveFile(
      tempFilePath: tempFilePath,
      displayName: sanitized,
      mimeType: effectiveMime,
    );
  }

  @override
  Future<List<SavedFile>> saveMultipleFiles({
    required List<String> tempFilePaths,
    required String baseDisplayName,
    required String extension,
    required String mimeType,
  }) async {
    final saved = <SavedFile>[];
    final cleanExt = extension.replaceFirst(RegExp(r'^\.+'), '').toLowerCase();
    final stem = stripExtension(sanitizeFileName(baseDisplayName));
    for (var i = 0; i < tempFilePaths.length; i++) {
      final numberedName = buildNumberedFileName(
        stem: stem,
        index: i + 1,
        extension: cleanExt,
      );
      final result = await saveFile(
        tempFilePath: tempFilePaths[i],
        displayName: numberedName,
        mimeType: mimeType,
      );
      saved.add(result);
    }
    return saved;
  }

  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) {
    final effectiveMime = mimeType ?? mimeTypeForFilename(savedFile.name);
    return _platform.openFile(uri: savedFile.uri, mimeType: effectiveMime);
  }

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) {
    final effectiveMime = mimeType ?? mimeTypeForFilename(savedFile.name);
    return _platform.shareFile(
      uri: savedFile.uri,
      name: savedFile.name,
      mimeType: effectiveMime,
    );
  }

  static bool _isWebPath(String path) =>
      path.startsWith('blob:') || path.startsWith('browser-download://');

  /// Sanitizes a user-facing filename while preserving its extension.
  static String sanitizeFileName(
    String rawName, {
    String fallbackBase = 'converted_file',
    int maxLength = 180,
  }) {
    final baseOnly = rawName.trim().split(RegExp(r'[/\\]')).last;
    // Remove control characters and reserved filesystem characters.
    var cleaned = baseOnly
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Strip leading/trailing dots and spaces.
    cleaned = cleaned.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');

    if (cleaned.isEmpty) {
      return fallbackBase;
    }

    final ext = FileFormatUtils.extractExtension(cleaned);
    final suffix = ext.isNotEmpty ? '.$ext' : '';
    var stem = suffix.isNotEmpty && cleaned.toLowerCase().endsWith(suffix)
        ? cleaned.substring(0, cleaned.length - suffix.length)
        : cleaned;

    stem = stem.replaceAll(RegExp(r'^[.\s_]+|[.\s]+$'), '');
    if (stem.isEmpty) {
      stem = fallbackBase;
    }

    final maxStemLen = (maxLength - suffix.length).clamp(16, maxLength);
    if (stem.length > maxStemLen) {
      stem = stem.substring(0, maxStemLen).trimRight();
    }

    return '$stem$suffix';
  }

  /// Strips the extension from [filename], returning only the stem.
  static String stripExtension(String filename) {
    final ext = FileFormatUtils.extractExtension(filename);
    if (ext.isEmpty) return filename;
    final suffix = '.$ext';
    if (filename.toLowerCase().endsWith(suffix)) {
      return filename.substring(0, filename.length - suffix.length);
    }
    return filename;
  }

  /// Resolves name collisions using `"name (1).ext"`, `"name (2).ext"`, etc.
  static String resolveCollision(
    String desiredName,
    bool Function(String candidate) exists,
  ) {
    final sanitized = sanitizeFileName(desiredName);
    if (!exists(sanitized)) {
      return sanitized;
    }

    final ext = FileFormatUtils.extractExtension(sanitized);
    final suffix = ext.isNotEmpty ? '.$ext' : '';
    final stem = stripExtension(sanitized);

    var counter = 1;
    while (true) {
      final candidate = '$stem ($counter)$suffix';
      if (!exists(candidate)) {
        return candidate;
      }
      counter++;
    }
  }

  /// Builds a numbered filename for multi-file outputs (e.g. `scan_1.jpg`).
  static String buildNumberedFileName({
    required String stem,
    required int index,
    required String extension,
  }) {
    final cleanStem = sanitizeFileName(stem, fallbackBase: 'file');
    final cleanExt = extension.replaceFirst(RegExp(r'^\.+'), '').toLowerCase();
    return cleanExt.isEmpty
        ? '${cleanStem}_$index'
        : '${cleanStem}_$index.$cleanExt';
  }

  /// Returns a standard MIME type for [filename], defaulting to `application/octet-stream`.
  static String mimeTypeForFilename(String filename) {
    final ext = FileFormatUtils.extractExtension(filename).toLowerCase();
    return _mimeByExtension[ext] ?? 'application/octet-stream';
  }

  static const Map<String, String> _mimeByExtension = {
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'tiff': 'image/tiff',
    'tif': 'image/tiff',
    'bmp': 'image/bmp',
    'ico': 'image/x-icon',
    'avif': 'image/avif',
    'heic': 'image/heic',
    'heif': 'image/heif',
    'svg': 'image/svg+xml',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'odt': 'application/vnd.oasis.opendocument.text',
    'ods': 'application/vnd.oasis.opendocument.spreadsheet',
    'odp': 'application/vnd.oasis.opendocument.presentation',
    'rtf': 'application/rtf',
    'txt': 'text/plain',
    'html': 'text/html',
    'htm': 'text/html',
    'md': 'text/markdown',
    'csv': 'text/csv',
    'json': 'application/json',
    'xml': 'application/xml',
    'yaml': 'application/x-yaml',
    'yml': 'application/x-yaml',
    'epub': 'application/epub+zip',
    'zip': 'application/zip',
  };
}
