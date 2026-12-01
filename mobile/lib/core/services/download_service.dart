import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/download_io_helper.dart'
    if (dart.library.js_interop) 'package:convertly_mobile/core/services/download_web_helper.dart'
    as platform;
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:dio/dio.dart';

/// Downloads, opens, and shares converted files via signed URLs,
/// persisting every saved file through [FileSaver].
abstract interface class DownloadService {
  Future<SavedFile> downloadFile({
    required String url,
    required String filename,
    String? mimeType,
    platform.DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  });

  Future<void> openFile(SavedFile savedFile, {String? mimeType});

  Future<void> shareFile(SavedFile savedFile, {String? mimeType});
}

class DeviceDownloadService implements DownloadService {
  DeviceDownloadService({
    Dio? dio,
    FileSaver? fileSaver,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(minutes: 5),
             ),
           ),
       _fileSaver = fileSaver ?? DeviceFileSaver();

  final Dio _dio;
  final FileSaver _fileSaver;

  @override
  Future<SavedFile> downloadFile({
    required String url,
    required String filename,
    String? mimeType,
    platform.DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      return await platform.downloadToDevice(
        dio: _dio,
        fileSaver: _fileSaver,
        url: url,
        filename: filename,
        mimeType: mimeType,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } on AppError {
      rethrow;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 403 || status == 404 || status == 410) {
        throw const ExpiredError(
          friendlyMessage: 'This download link has expired.',
        );
      }
      throw const DownloadInterruptedError();
    }
  }

  @override
  Future<void> openFile(SavedFile savedFile, {String? mimeType}) =>
      platform.openLocalFile(
        fileSaver: _fileSaver,
        savedFile: savedFile,
        mimeType: mimeType,
      );

  @override
  Future<void> shareFile(SavedFile savedFile, {String? mimeType}) =>
      platform.shareLocalFile(
        fileSaver: _fileSaver,
        savedFile: savedFile,
        mimeType: mimeType,
      );
}
