import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/data/dtos/uploads_dto.dart';
import 'package:convertly_mobile/domain/models/signed_upload.dart';
import 'package:dio/dio.dart';

typedef UploadProgressCallback = void Function(int sentBytes, int totalBytes);

abstract interface class UploadRepository {
  Future<SignedUpload> signUpload({
    required String filename,
    required int sizeBytes,
    CancelToken? cancelToken,
  });

  Future<void> uploadToSignedUrl({
    required String uploadUrl,
    required Stream<List<int>> Function() openStream,
    required int sizeBytes,
    required String contentType,
    UploadProgressCallback? onProgress,
    CancelToken? cancelToken,
  });
}

class ApiUploadRepository implements UploadRepository {
  ApiUploadRepository(this._client, {Dio? storageDio})
    : _storageDio =
          storageDio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(minutes: 5),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  final ApiClient _client;
  final Dio _storageDio;

  @override
  Future<SignedUpload> signUpload({
    required String filename,
    required int sizeBytes,
    CancelToken? cancelToken,
  }) async {
    final requestDto = SignUploadRequestDto(
      filename: filename,
      sizeBytes: sizeBytes,
    );
    final response = await _client.post<Object?>(
      '/uploads/sign',
      data: requestDto.toJson(),
      cancelToken: cancelToken,
    );
    return SignUploadResponseDto.fromJson(response.data).toDomain();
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
    try {
      await _storageDio.put<void>(
        uploadUrl,
        data: openStream(),
        cancelToken: cancelToken,
        options: Options(
          headers: {
            Headers.contentTypeHeader: contentType,
            Headers.contentLengthHeader: sizeBytes,
          },
        ),
        onSendProgress: onProgress,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        rethrow;
      }
      throw const NetworkError(
        friendlyMessage: 'File upload failed.',
        nextAction: 'Check your connection and retry the upload.',
      );
    }
  }
}
