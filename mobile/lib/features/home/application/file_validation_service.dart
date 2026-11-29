import 'dart:math' as math;

import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';

/// Result of validating a picked file before navigating to Conversion Setup.
sealed class FileValidationResult {
  const FileValidationResult();
}

final class FileValidationSuccess extends FileValidationResult {
  const FileValidationSuccess(this.file);
  final PickedFileInfo file;
}

final class FileMagicMismatch extends FileValidationResult {
  const FileMagicMismatch({
    required this.file,
    required this.declaredExtension,
    required this.sniffedExtension,
  });

  final PickedFileInfo file;
  final String declaredExtension;
  final String sniffedExtension;
}

final class FileEmptyError extends FileValidationResult {
  const FileEmptyError(this.filename);
  final String filename;
}

final class FileTooLargeError extends FileValidationResult {
  const FileTooLargeError({
    required this.extension,
    required this.maxMb,
    required this.actualMb,
  });

  final String extension;
  final int maxMb;
  final String actualMb;

  String get message =>
      '${extension.toUpperCase()} files must be under $maxMb MB. Yours is $actualMb MB.';
}

final class FileUnsupportedError extends FileValidationResult {
  const FileUnsupportedError({
    required this.extension,
    required this.suggestions,
  });

  final String extension;
  final List<String> suggestions;
}

/// Validates picked files against magic bytes, supported formats, and size limits.
class FileValidationService {
  const FileValidationService(this._formatsService);

  final FormatsService _formatsService;

  FileValidationResult validate(
    PickedFileInfo file, {
    bool ignoreMagicMismatch = false,
  }) {
    if (file.sizeBytes <= 0) {
      return FileEmptyError(file.filename);
    }

    final ext = file.declaredExtension.toLowerCase();
    final sniffed = FileFormatUtils.sniffMagicBytes(file.headerBytes);

    if (!ignoreMagicMismatch &&
        sniffed != null &&
        !FileFormatUtils.isMagicCompatible(
          declaredExtension: ext,
          sniffedType: sniffed,
        )) {
      return FileMagicMismatch(
        file: file,
        declaredExtension: ext,
        sniffedExtension: sniffed,
      );
    }

    if (ext.isEmpty || _formatsService.targetsFor(ext).isEmpty) {
      return FileUnsupportedError(
        extension: ext,
        suggestions: _closestSupported(ext),
      );
    }

    final maxBytes = _formatsService.limitsFor(ext);
    if (file.sizeBytes > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).round();
      final actualMb = (file.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
      return FileTooLargeError(
        extension: ext,
        maxMb: maxMb,
        actualMb: actualMb,
      );
    }

    return FileValidationSuccess(file);
  }

  /// Applies a one-tap fix by renaming the extension to [newExtension].
  PickedFileInfo applyExtensionFix(
    PickedFileInfo file,
    String newExtension,
  ) {
    final cleanExt = newExtension.toLowerCase().replaceFirst(
      RegExp(r'^\.'),
      '',
    );
    final name = file.filename;
    final dotIndex = name.lastIndexOf('.');
    final updatedName = dotIndex > 0
        ? '${name.substring(0, dotIndex)}.$cleanExt'
        : '$name.$cleanExt';

    return file.copyWith(
      filename: updatedName,
      declaredExtension: cleanExt,
    );
  }

  List<String> _closestSupported(String ext) {
    final all = _formatsService.allSourceFormats();
    if (all.isEmpty) return const ['PDF', 'PNG', 'JPG', 'DOCX'];
    if (ext.isEmpty) return all.take(5).toList();

    final upper = ext.toUpperCase();
    final scored =
        all
            .map(
              (candidate) =>
                  MapEntry(candidate, _editDistance(upper, candidate)),
            )
            .toList()
          ..sort((a, b) => a.value.compareTo(b.value));

    return scored.take(4).map((e) => e.key).toList();
  }

  int _editDistance(String a, String b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final curr = List<int>.filled(b.length + 1, 0);
      curr[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      prev = curr;
    }
    return prev[b.length];
  }
}
