import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';

/// Pure Dart sealed state machine shared across Conversion Setup, Processing, and Result.
sealed class ConversionState {
  const ConversionState();
}

final class ConversionIdle extends ConversionState {
  const ConversionIdle();
}

final class ConversionFileSelected extends ConversionState {
  const ConversionFileSelected({
    required this.filename,
    required this.sizeBytes,
    required this.sourceFormat,
    this.targetFormat,
  });

  final String filename;
  final int sizeBytes;
  final String sourceFormat;
  final String? targetFormat;
}

final class ConversionValidating extends ConversionState {
  const ConversionValidating({
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
  });

  final String filename;
  final String sourceFormat;
  final String targetFormat;
}

final class ConversionWakingServer extends ConversionState {
  const ConversionWakingServer({
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
    required this.elapsedSeconds,
  });

  final String filename;
  final String sourceFormat;
  final String targetFormat;
  final int elapsedSeconds;
}

final class ConversionUploading extends ConversionState {
  const ConversionUploading({
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
    required this.sentBytes,
    required this.totalBytes,
    this.currentFileIndex = 1,
    this.totalFiles = 1,
    this.overallSentBytes,
    this.overallTotalBytes,
  });

  final String filename;
  final String sourceFormat;
  final String targetFormat;
  final int sentBytes;
  final int totalBytes;
  final int currentFileIndex;
  final int totalFiles;
  final int? overallSentBytes;
  final int? overallTotalBytes;

  double get currentFileProgress =>
      totalBytes > 0 ? (sentBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  double get progress {
    final oSent = overallSentBytes;
    final oTotal = overallTotalBytes;
    if (oSent != null && oTotal != null && oTotal > 0) {
      return (oSent / oTotal).clamp(0.0, 1.0);
    }
    return currentFileProgress;
  }
}

final class ConversionCreatingJob extends ConversionState {
  const ConversionCreatingJob({
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
    required this.sizeBytes,
  });

  final String filename;
  final String sourceFormat;
  final String targetFormat;
  final int sizeBytes;
}

final class ConversionQueued extends ConversionState {
  const ConversionQueued({
    required this.jobId,
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
    required this.sizeBytes,
    required this.elapsedSeconds,
    this.retryAfterSeconds,
  });

  final String jobId;
  final String filename;
  final String sourceFormat;
  final String targetFormat;
  final int sizeBytes;
  final int elapsedSeconds;
  final int? retryAfterSeconds;
}

final class ConversionProcessing extends ConversionState {
  const ConversionProcessing({
    required this.jobId,
    required this.filename,
    required this.sourceFormat,
    required this.targetFormat,
    required this.sizeBytes,
    required this.elapsedSeconds,
    this.retryAfterSeconds,
    this.isLocal = false,
    this.currentItem = 0,
    this.totalItems = 0,
    this.progressFraction,
  });

  final String jobId;
  final String filename;
  final String sourceFormat;
  final String targetFormat;
  final int sizeBytes;
  final int elapsedSeconds;
  final int? retryAfterSeconds;
  final bool isLocal;
  final int currentItem;
  final int totalItems;
  final double? progressFraction;
}

final class ConversionDone extends ConversionState {
  const ConversionDone({required this.job});

  final ConversionJob job;
}

final class ConversionFailed extends ConversionState {
  const ConversionFailed({
    required this.error,
    required this.canRetry,
    this.filename,
    this.sourceFormat,
    this.targetFormat,
  });

  final AppError error;
  final bool canRetry;
  final String? filename;
  final String? sourceFormat;
  final String? targetFormat;
}

final class ConversionExpired extends ConversionState {
  const ConversionExpired({
    required this.message,
  });

  final String message;
}

final class ConversionCancelled extends ConversionState {
  const ConversionCancelled();
}
