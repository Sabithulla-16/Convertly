import 'dart:io';
import 'dart:isolate';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Manages per-session temporary directories, proxy/thumbnail generation,
/// and startup orphan cleanup for the Document Scanner.
class ScanSessionStorage {
  ScanSessionStorage({
    Future<Directory> Function()? cacheDirProvider,
  }) : _cacheDirProvider = cacheDirProvider ?? getTemporaryDirectory;

  static const String sessionPrefix = 'convertly_scan_';
  final Future<Directory> Function() _cacheDirProvider;

  Future<Directory> createSessionDir(String sessionId) async {
    final root = await _cacheDirProvider();
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}$sessionPrefix$sessionId',
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> deleteSessionDir(String sessionDirPath) async {
    try {
      final dir = Directory(sessionDirPath);
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } on Object {
      // Best-effort temp cleanup.
    }
  }

  /// Deletes orphaned `convertly_scan_*` folders left in cache from prior runs.
  Future<int> cleanupOrphanedSessions({String? activeSessionId}) async {
    var removed = 0;
    try {
      final root = await _cacheDirProvider();
      if (!root.existsSync()) return 0;
      final activeName = activeSessionId != null
          ? '$sessionPrefix$activeSessionId'
          : null;
      for (final entity in root.listSync()) {
        if (entity is! Directory) continue;
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!name.startsWith(sessionPrefix)) continue;
        if (activeName != null && name == activeName) continue;
        try {
          await entity.delete(recursive: true);
          removed++;
        } on Object {
          // Ignore locked files.
        }
      }
    } on Object {
      // Ignore cache enumeration errors.
    }
    return removed;
  }

  /// Copies the original image into [sessionDirPath], generates downscaled
  /// proxy and thumbnail files in a background isolate, and returns paths + dimensions.
  Future<
    ({
      String originalPath,
      String proxyPath,
      String thumbPath,
      int width,
      int height,
    })
  >
  ingestImage({
    required String sourcePath,
    required String sessionDirPath,
    required String pageId,
  }) async {
    final sourceFile = File(sourcePath);
    if (!sourceFile.existsSync()) {
      throw const LocalUnreadableFileError();
    }
    final sourceSize = await sourceFile.length();
    if (sourceSize <= 0) {
      throw const ValidationError(
        friendlyMessage: 'This image is empty.',
        nextAction: 'Choose or capture another image.',
      );
    }

    final originalDest =
        '$sessionDirPath${Platform.pathSeparator}${pageId}_orig.jpg';
    final proxyDest =
        '$sessionDirPath${Platform.pathSeparator}${pageId}_proxy.jpg';
    final thumbDest =
        '$sessionDirPath${Platform.pathSeparator}${pageId}_thumb.jpg';

    // Copy original first so it is preserved untouched on disk.
    await sourceFile.copy(originalDest);

    try {
      final dims = await Isolate.run(
        () => _generateProxyAndThumb(
          originalPath: originalDest,
          proxyPath: proxyDest,
          thumbPath: thumbDest,
        ),
      );
      return (
        originalPath: originalDest,
        proxyPath: proxyDest,
        thumbPath: thumbDest,
        width: dims.width,
        height: dims.height,
      );
    } on AppError {
      await _deleteQuietly(originalDest);
      await _deleteQuietly(proxyDest);
      await _deleteQuietly(thumbDest);
      rethrow;
    } on Object {
      await _deleteQuietly(originalDest);
      await _deleteQuietly(proxyDest);
      await _deleteQuietly(thumbDest);
      throw const LocalUnreadableFileError();
    }
  }

  static Future<({int width, int height})> _generateProxyAndThumb({
    required String originalPath,
    required String proxyPath,
    required String thumbPath,
  }) async {
    final bytes = await File(originalPath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const LocalUnreadableFileError();
    }
    final oriented = img.bakeOrientation(decoded);

    final proxy = _resizeLongEdge(oriented, ScanLimits.proxyMaxEdgePx);
    await File(proxyPath).writeAsBytes(
      img.encodeJpg(proxy, quality: 85),
      flush: true,
    );

    final thumb = _resizeLongEdge(oriented, ScanLimits.thumbMaxEdgePx);
    await File(thumbPath).writeAsBytes(
      img.encodeJpg(thumb, quality: 78),
      flush: true,
    );

    return (width: oriented.width, height: oriented.height);
  }

  static img.Image _resizeLongEdge(img.Image src, int maxEdge) {
    final longest = src.width > src.height ? src.width : src.height;
    if (longest <= maxEdge) return src;
    if (src.width >= src.height) {
      return img.copyResize(
        src,
        width: maxEdge,
        interpolation: img.Interpolation.linear,
      );
    }
    return img.copyResize(
      src,
      height: maxEdge,
      interpolation: img.Interpolation.linear,
    );
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } on Object {
      // Ignore cleanup errors.
    }
  }
}
