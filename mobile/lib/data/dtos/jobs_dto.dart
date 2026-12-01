import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/data/dtos/dto_parser.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';

/// Request DTO matching backend `POST /jobs` (`JobCreateRequest`).
class JobCreateRequestDto {
  const JobCreateRequestDto({
    required this.inputPath,
    required this.originalFilename,
    required this.sizeBytes,
    required this.targetFormat,
    this.options = const {},
  });

  final String inputPath;
  final String originalFilename;
  final int sizeBytes;
  final String targetFormat;
  final Map<String, dynamic> options;

  Map<String, dynamic> toJson() => {
    'input_path': inputPath,
    'original_filename': originalFilename,
    'size_bytes': sizeBytes,
    'target_format': targetFormat,
    'options': options,
  };
}

/// Response DTO matching backend `POST /jobs` and `GET /jobs/{id}` (`JobResponse`).
class JobResponseDto {
  const JobResponseDto({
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

  factory JobResponseDto.fromJson(Object? raw) {
    final json = DtoParser.requireMap(raw);
    final rawWarnings = json['warnings'];
    final warnings = <String>[];
    if (rawWarnings != null) {
      if (rawWarnings is! List<dynamic>) {
        throw ContractMismatchError(
          field: 'warnings',
          expected: 'List<String>?',
          actual: '${rawWarnings.runtimeType}($rawWarnings)',
        );
      }
      for (final w in rawWarnings) {
        if (w is String) {
          warnings.add(w);
        } else if (w is Map<String, dynamic> && w['message'] is String) {
          warnings.add(w['message'] as String);
        }
      }
    }

    String? parsedErrorCode;
    final rawError = json['error'];
    if (rawError is Map<String, dynamic> && rawError['code'] != null) {
      parsedErrorCode = rawError['code'].toString();
    }

    return JobResponseDto(
      id: DtoParser.requireString(json, 'id'),
      status: DtoParser.requireString(json, 'status'),
      inputPath: DtoParser.requireString(json, 'input_path'),
      outputPath: DtoParser.optionalString(json, 'output_path'),
      sourceFormat: DtoParser.requireString(json, 'source_format'),
      targetFormat: DtoParser.requireString(json, 'target_format'),
      originalFilename: DtoParser.requireString(json, 'original_filename'),
      sizeBytes: DtoParser.requireInt(json, 'size_bytes'),
      errorMessage: DtoParser.optionalString(json, 'error_message'),
      errorCode: parsedErrorCode,
      createdAt: DtoParser.requireDateTime(json, 'created_at'),
      startedAt: DtoParser.optionalDateTime(json, 'started_at'),
      finishedAt: DtoParser.optionalDateTime(json, 'finished_at'),
      expiresAt: DtoParser.requireDateTime(json, 'expires_at'),
      attempts: DtoParser.optionalInt(json, 'attempts') ?? 0,
      maxAttempts: DtoParser.optionalInt(json, 'max_attempts') ?? 3,
      downloadUrl: DtoParser.optionalString(json, 'download_url'),
      warnings: warnings,
    );
  }

  final String id;
  final String status;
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

  ConversionJob toDomain() {
    final parsedStatus = switch (status) {
      'queued' => BackendJobStatus.queued,
      'processing' => BackendJobStatus.processing,
      'done' => BackendJobStatus.done,
      'failed' => BackendJobStatus.failed,
      'expired' => BackendJobStatus.expired,
      _ => throw ContractMismatchError(
        field: 'status',
        expected: 'queued|processing|done|failed|expired',
        actual: status,
      ),
    };

    return ConversionJob(
      id: id,
      status: parsedStatus,
      inputPath: inputPath,
      outputPath: outputPath,
      sourceFormat: sourceFormat.toLowerCase(),
      targetFormat: targetFormat.toLowerCase(),
      originalFilename: originalFilename,
      sizeBytes: sizeBytes,
      errorMessage: errorMessage,
      errorCode: errorCode,
      createdAt: createdAt,
      startedAt: startedAt,
      finishedAt: finishedAt,
      expiresAt: expiresAt,
      attempts: attempts,
      maxAttempts: maxAttempts,
      downloadUrl: downloadUrl,
      warnings: warnings,
    );
  }
}
