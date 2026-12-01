import 'dart:io';

import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:dio/dio.dart';

typedef DownloadProgressCallback =
    void Function(int receivedBytes, int totalBytes);

Future<SavedFile> downloadToDevice({
  required Dio dio,
  required FileSaver fileSaver,
  required String url,
  required String filename,
  String? mimeType,
  DownloadProgressCallback? onProgress,
  CancelToken? cancelToken,
}) async {
  final tempDir = await Directory.systemTemp.createTemp('convertly_dl_');
  final safeTempName = DeviceFileSaver.sanitizeFileName(filename);
  final tempPath = '${tempDir.path}${Platform.pathSeparator}$safeTempName';

  try {
    await dio.download(
      url,
      tempPath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
    );

    final effectiveMime =
        mimeType ?? DeviceFileSaver.mimeTypeForFilename(safeTempName);
    return await fileSaver.saveFile(
      tempFilePath: tempPath,
      displayName: safeTempName,
      mimeType: effectiveMime,
    );
  } finally {
    try {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    } on Object {
      // Best-effort cleanup of temp download directory.
    }
  }
}

Future<void> openLocalFile({
  required FileSaver fileSaver,
  required SavedFile savedFile,
  String? mimeType,
}) {
  return fileSaver.openFile(savedFile, mimeType: mimeType);
}

Future<void> shareLocalFile({
  required FileSaver fileSaver,
  required SavedFile savedFile,
  String? mimeType,
}) {
  return fileSaver.shareFile(savedFile, mimeType: mimeType);
}
