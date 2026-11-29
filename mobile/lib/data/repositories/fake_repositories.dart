import 'package:convertly_mobile/data/repositories/formats_repository.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:convertly_mobile/domain/models/signed_upload.dart';
import 'package:dio/dio.dart';

/// Test-only fake [HealthRepository]. Never wired into the production app.
class FakeHealthRepository implements HealthRepository {
  FakeHealthRepository({
    Future<HealthStatus> Function()? onCheck,
  }) : _onCheck = onCheck;

  final Future<HealthStatus> Function()? _onCheck;

  @override
  Future<HealthStatus> checkHealth({CancelToken? cancelToken}) async {
    if (_onCheck != null) return _onCheck();
    return const HealthStatus(
      status: 'ok',
      appName: 'Convertly',
      version: '1.0.0',
      environment: 'test',
      maxFileSizeMb: 50,
      fileTtlHours: 24,
    );
  }
}

/// Test-only fake [FormatsRepository]. Never wired into the production app.
class FakeFormatsRepository implements FormatsRepository {
  FakeFormatsRepository({FormatsCatalog? catalog}) : _catalog = catalog;

  final FormatsCatalog? _catalog;

  @override
  Future<FormatsCatalog> fetchFormats({CancelToken? cancelToken}) async {
    return _catalog ??
        const FormatsCatalog(
          totalPairs: 2,
          pairs: [
            FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
            FormatPair(source: 'pdf', target: 'docx', converter: 'pdf2docx'),
          ],
          bySource: {
            'png': ['jpg'],
            'pdf': ['docx'],
          },
        );
  }
}

/// Test-only fake [UploadRepository]. Never wired into the production app.
class FakeUploadRepository implements UploadRepository {
  FakeUploadRepository({
    this.onSign,
    this.onUpload,
  });

  final Future<SignedUpload> Function(String filename, int sizeBytes)? onSign;
  final Future<void> Function(UploadProgressCallback? onProgress)? onUpload;

  @override
  Future<SignedUpload> signUpload({
    required String filename,
    required int sizeBytes,
    CancelToken? cancelToken,
  }) async {
    if (onSign != null) return onSign!(filename, sizeBytes);
    return SignedUpload(
      uploadUrl: 'https://example.supabase.co/storage/v1/object/sign/test',
      objectPath: 'uploads/test/$filename',
      bucket: 'convertly-files',
      sanitizedFilename: filename,
      sourceFormat: filename.split('.').last.toLowerCase(),
      expiresInSeconds: 300,
    );
  }

  @override
  Future<void> uploadToSignedUrl({
    required String uploadUrl,
    required Stream<List<int>> Function() openStream,
    required int sizeBytes,
    required String contentType,
    UploadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (onUpload != null) {
      await onUpload!(onProgress);
      return;
    }
    onProgress?.call(sizeBytes ~/ 2, sizeBytes);
    onProgress?.call(sizeBytes, sizeBytes);
  }
}

/// Test-only fake [JobsRepository]. Never wired into the production app.
class FakeJobsRepository implements JobsRepository {
  FakeJobsRepository({
    this.onCreate,
    this.onGet,
  });

  final Future<ConversionJob> Function()? onCreate;
  final Future<ConversionJob> Function(String jobId)? onGet;

  @override
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  }) async {
    if (onCreate != null) return onCreate!();
    final now = DateTime.now().toUtc();
    return ConversionJob(
      id: 'job-123',
      status: BackendJobStatus.queued,
      inputPath: inputPath,
      sourceFormat: originalFilename.split('.').last.toLowerCase(),
      targetFormat: targetFormat,
      originalFilename: originalFilename,
      sizeBytes: sizeBytes,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
    );
  }

  @override
  Future<ConversionJob> getJob(String jobId, {CancelToken? cancelToken}) async {
    if (onGet != null) return onGet!(jobId);
    final now = DateTime.now().toUtc();
    return ConversionJob(
      id: jobId,
      status: BackendJobStatus.done,
      inputPath: 'uploads/test/file.png',
      outputPath: 'outputs/test/file.jpg',
      sourceFormat: 'png',
      targetFormat: 'jpg',
      originalFilename: 'file.png',
      sizeBytes: 1024,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
      downloadUrl: 'https://example.supabase.co/download/file.jpg',
    );
  }
}
