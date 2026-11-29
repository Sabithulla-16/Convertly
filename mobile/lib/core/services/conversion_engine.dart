import 'dart:async';

import 'package:convertly_mobile/domain/state/conversion_state.dart';

/// Input payload required to run a file conversion.
class ConversionInput {
  const ConversionInput({
    required this.filename,
    required this.sizeBytes,
    required this.sourceFormat,
    required this.targetFormat,
    required this.contentType,
    required this.openStream,
    this.options = const {},
  });

  final String filename;
  final int sizeBytes;
  final String sourceFormat;
  final String targetFormat;
  final String contentType;
  final Stream<List<int>> Function() openStream;
  final Map<String, dynamic> options;
}

/// Input payload for multi-file or tool-operation conversions.
class MultiFileConversionInput {
  const MultiFileConversionInput({
    required this.inputs,
    this.extraOptions = const {},
    this.displayFilename,
  });

  final List<ConversionInput> inputs;
  final Map<String, dynamic> extraOptions;
  final String? displayFilename;

  int get totalSizeBytes =>
      inputs.fold<int>(0, (sum, item) => sum + item.sizeBytes);
}

/// Identifies which execution engine handles a conversion.
enum ConversionEngineType {
  local,
  remote,
}

/// Progress snapshot emitted by an engine during conversion.
class ConversionProgress {
  const ConversionProgress({
    required this.stage,
    required this.state,
    this.currentItem = 0,
    this.totalItems = 0,
    this.fraction,
  });

  final String stage;
  final ConversionState state;
  final int currentItem;
  final int totalItems;
  final double? fraction;
}

/// Common interface for local (on-device) and remote (backend) conversion engines.
abstract interface class ConversionEngine {
  ConversionEngineType get type;

  /// Returns `true` if this engine can handle `(sourceFormat -> targetFormat)`.
  bool supports(
    String sourceFormat,
    String targetFormat, {
    String? action,
  });

  /// Broadcast stream of progress snapshots for active conversions.
  Stream<ConversionProgress> get progressStream;

  /// Starts a conversion and emits [ConversionState] updates until completion,
  /// failure, or cancellation.
  Stream<ConversionState> convert(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  });

  /// Cancels any active conversion immediately.
  Future<void> cancel();

  /// Updates foreground/background lifecycle state.
  void setAppInForeground({required bool inForeground});

  /// Resumes any persisted job if supported by this engine.
  Future<bool> resumePersistedJobIfAny();

  /// Releases resources held by the engine.
  void dispose();
}
