import 'package:flutter/foundation.dart';

enum BackendJobStatus {
  queued,
  processing,
  done,
  failed,
  expired,
}

@immutable
class ConversionJob {
  const ConversionJob({
    required this.id,
    required this.status,
    required this.inputPath,
    required this.sourceFormat,
    required this.targetFormat,
    required this.originalFilename,
    required this.sizeBytes,
    required this.createdAt,
    required this.expiresAt,
    this.outputPath,
    this.errorMessage,
    this.errorCode,
    this.startedAt,
    this.finishedAt,
    this.attempts = 0,
    this.maxAttempts = 3,
    this.downloadUrl,
    this.warnings = const [],
  });

  final String id;
  final BackendJobStatus status;
  final String inputPath;
  final String? outputPath;
  final String sourceFormat;
  final String targetFormat;
  final String originalFilename;
  final int sizeBytes;
  final String? errorMessage;
  final String? errorCode;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime expiresAt;
  final int attempts;
  final int maxAttempts;
  final String? downloadUrl;
  final List<String> warnings;
}
