import 'package:flutter/foundation.dart';

/// Represents a user-selected file ready for validation and conversion setup.
@immutable
class PickedFileInfo {
  const PickedFileInfo({
    required this.filename,
    required this.sizeBytes,
    required this.declaredExtension,
    required this.headerBytes,
    required this.contentType,
    required this.openStream,
  });

  final String filename;
  final int sizeBytes;
  final String declaredExtension;
  final List<int> headerBytes;
  final String contentType;
  final Stream<List<int>> Function() openStream;

  PickedFileInfo copyWith({
    String? filename,
    String? declaredExtension,
    String? contentType,
  }) {
    return PickedFileInfo(
      filename: filename ?? this.filename,
      sizeBytes: sizeBytes,
      declaredExtension: declaredExtension ?? this.declaredExtension,
      headerBytes: headerBytes,
      contentType: contentType ?? this.contentType,
      openStream: openStream,
    );
  }
}

/// Result of attempting to pick a file from device storage or photo library.
sealed class FilePickOutcome {
  const FilePickOutcome();
}

final class FilePickSuccess extends FilePickOutcome {
  const FilePickSuccess(this.file);
  final PickedFileInfo file;
}

final class FilePickCancelled extends FilePickOutcome {
  const FilePickCancelled();
}

final class FilePickPermissionDenied extends FilePickOutcome {
  const FilePickPermissionDenied({required this.sourceName});
  final String sourceName;
}

final class FilePickFailure extends FilePickOutcome {
  const FilePickFailure(this.message);
  final String message;
}

/// Result of attempting to pick one or more files from device storage.
sealed class MultiFilePickOutcome {
  const MultiFilePickOutcome();
}

final class MultiFilePickSuccess extends MultiFilePickOutcome {
  const MultiFilePickSuccess(this.files);
  final List<PickedFileInfo> files;
}

final class MultiFilePickCancelled extends MultiFilePickOutcome {
  const MultiFilePickCancelled();
}

final class MultiFilePickPermissionDenied extends MultiFilePickOutcome {
  const MultiFilePickPermissionDenied({required this.sourceName});
  final String sourceName;
}

final class MultiFilePickFailure extends MultiFilePickOutcome {
  const MultiFilePickFailure(this.message);
  final String message;
}
