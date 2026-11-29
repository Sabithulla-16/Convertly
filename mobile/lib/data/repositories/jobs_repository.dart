import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/data/dtos/jobs_dto.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:dio/dio.dart';

abstract interface class JobsRepository {
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  });

  Future<ConversionJob> getJob(String jobId, {CancelToken? cancelToken});
}

class ApiJobsRepository implements JobsRepository {
  const ApiJobsRepository(this._client);

  final ApiClient _client;

  @override
  Future<ConversionJob> createJob({
    required String inputPath,
    required String originalFilename,
    required int sizeBytes,
    required String targetFormat,
    Map<String, dynamic> options = const {},
    CancelToken? cancelToken,
  }) async {
    final requestDto = JobCreateRequestDto(
      inputPath: inputPath,
      originalFilename: originalFilename,
      sizeBytes: sizeBytes,
      targetFormat: targetFormat,
      options: options,
    );
    final response = await _client.post<Object?>(
      '/jobs',
      data: requestDto.toJson(),
      cancelToken: cancelToken,
    );
    return JobResponseDto.fromJson(response.data).toDomain();
  }

  @override
  Future<ConversionJob> getJob(String jobId, {CancelToken? cancelToken}) async {
    final response = await _client.get<Object?>(
      '/jobs/$jobId',
      cancelToken: cancelToken,
    );
    return JobResponseDto.fromJson(response.data).toDomain();
  }
}
