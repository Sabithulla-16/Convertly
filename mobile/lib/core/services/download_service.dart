import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/download_io_helper.dart'
    if (dart.library.js_interop) 'package:convertly_mobile/core/services/download_web_helper.dart'
    as platform;
import 'package:dio/dio.dart';

/// Downloads, opens, and shares converted files via signed URLs.
abstract interface class DownloadService {
  Future<String> downloadFile({
    required String url,
    required String filename,
    platform.DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  });

  Future<void> openFile(String filePath);

  Future<void> shareFile({
    required String filePath,
    required String filename,
  });
}

class DeviceDownloadService implements DownloadService {
  DeviceDownloadService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(minutes: 5),
            ),
          );

  final Dio _dio;

  @override
  Future<String> downloadFile({
    required String url,
    required String filename,
    platform.DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      return await platform.downloadToDevice(
        dio: _dio,
        url: url,
        filename: filename,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 403 || status == 404 || status == 410) {
        throw const ExpiredError(
          friendlyMessage: 'This download link has expired.',
        );
      }
      throw const NetworkError(
        friendlyMessage: 'Download failed.',
        nextAction: 'Check your connection and retry.',
      );
    }
  }

  @override
  Future<void> openFile(String filePath) => platform.openLocalFile(filePath);

  @override
  Future<void> shareFile({
    required String filePath,
    required String filename,
  }) => platform.shareLocalFile(filePath: filePath, filename: filename);
}
