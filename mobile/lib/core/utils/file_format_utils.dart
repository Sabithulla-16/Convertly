import 'dart:convert';

/// Supported conversion categories from the UI spec.
enum FormatCategory {
  pdf,
  image,
  office,
  data,
  text,
  other,
}

/// Utilities for extension detection, magic-byte sniffing, and file size formatting.
abstract final class FileFormatUtils {
  static const List<String> _compoundExtensions = [
    'tar.gz',
    'tar.bz2',
    'tar.xz',
  ];

  /// Extracts a normalized lowercase extension without a leading dot.
  ///
  /// Handles compound extensions like `archive.tar.gz` -> `tar.gz`,
  /// case insensitivity (`PDF` -> `pdf`), and dotfiles/no-extension (`''`).
  static String extractExtension(String filename) {
    final base = filename.trim().split(RegExp(r'[/\\]')).last;
    if (base.isEmpty || !base.contains('.')) {
      return '';
    }
    // Leading dot only (e.g. ".gitignore") has no extension.
    final lastDot = base.lastIndexOf('.');
    if (lastDot == 0) {
      return '';
    }

    final lower = base.toLowerCase();
    for (final compound in _compoundExtensions) {
      if (lower.endsWith('.$compound') && lower.length > compound.length + 1) {
        return compound;
      }
    }
    return lower.substring(lastDot + 1);
  }

  /// Sniffs the first ~16 bytes of a file to detect common formats.
  ///
  /// Returns a lowercase extension (e.g. `pdf`, `png`, `jpg`, `gif`, `webp`,
  /// `zip`, `heic`) or `null` if unknown.
  static String? sniffMagicBytes(List<int> bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46) {
      return 'pdf';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 6) {
      final header6 = ascii.decode(bytes.sublist(0, 6), allowInvalid: true);
      if (header6 == 'GIF87a' || header6 == 'GIF89a') {
        return 'gif';
      }
    }
    if (bytes.length >= 12) {
      final riff = ascii.decode(bytes.sublist(0, 4), allowInvalid: true);
      final webp = ascii.decode(bytes.sublist(8, 12), allowInvalid: true);
      if (riff == 'RIFF' && webp == 'WEBP') {
        return 'webp';
      }
    }
    // ZIP-based Office (DOCX, XLSX, PPTX, ODT, EPUB)
    if (bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07) &&
        (bytes[3] == 0x04 || bytes[3] == 0x06 || bytes[3] == 0x08)) {
      return 'zip';
    }
    // HEIC / HEIF (ISO BMFF `ftypheic`, `ftypheix`, `ftypmif1`, `ftypmsf1`)
    if (bytes.length >= 12) {
      final ftyp = ascii.decode(bytes.sublist(4, 8), allowInvalid: true);
      final brand = ascii.decode(bytes.sublist(8, 12), allowInvalid: true);
      if (ftyp == 'ftyp' &&
          const {
            'heic',
            'heix',
            'hevc',
            'hevx',
            'mif1',
            'msf1',
          }.contains(brand)) {
        return 'heic';
      }
    }
    return null;
  }

  /// Checks whether a sniffed magic-byte type matches the declared extension.
  static bool isMagicCompatible({
    required String declaredExtension,
    required String? sniffedType,
  }) {
    if (sniffedType == null) return true;
    final ext = declaredExtension.toLowerCase();
    if (sniffedType == ext) return true;
    if (sniffedType == 'jpg' && (ext == 'jpeg' || ext == 'jpe')) return true;
    if (sniffedType == 'heic' && ext == 'heif') return true;
    if (sniffedType == 'zip' &&
        const {
          'docx',
          'xlsx',
          'pptx',
          'odt',
          'ods',
          'odp',
          'epub',
          'zip',
        }.contains(ext)) {
      return true;
    }
    return false;
  }

  /// Formats [bytes] into a concise human-readable string (e.g. `22.4 MB`).
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  /// Truncates [filename] in the middle while preserving the extension.
  ///
  /// Example: `quarterly_financial_report_2026_final.pdf` -> `quarterly_fi...nal.pdf`.
  static String truncateMiddle(String filename, {int maxLength = 28}) {
    if (filename.length <= maxLength || maxLength < 10) {
      return filename;
    }
    final ext = extractExtension(filename);
    final suffix = ext.isNotEmpty ? '.$ext' : '';
    final available = maxLength - suffix.length - 3;
    if (available <= 2) {
      return '${filename.substring(0, maxLength - 3)}...';
    }
    final headLen = (available * 0.65).ceil();
    final tailLen = available - headLen;
    final stemLength = filename.length - suffix.length;
    final head = filename.substring(0, headLen);
    final tail = tailLen > 0
        ? filename.substring(stemLength - tailLen, stemLength)
        : '';
    return '$head...$tail$suffix';
  }
}
