import 'dart:io';

import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

typedef DownloadProgressCallback =
    void Function(int receivedBytes, int totalBytes);

Future<String> downloadToDevice({
  required Dio dio,
  required String url,
  required String filename,
  DownloadProgressCallback? onProgress,
  CancelToken? cancelToken,
}) async {
  Directory? targetDir;
  if (Platform.isAndroid ||
      Platform.isWindows ||
      Platform.isLinux ||
      Platform.isMacOS) {
    targetDir = await getDownloadsDirectory();
  }
  targetDir ??= await getApplicationDocumentsDirectory();

  final sanitized = filename.replaceAll(RegExp(r'[/\\]'), '_');
  final filePath = '${targetDir.path}${Platform.pathSeparator}$sanitized';

  await dio.download(
    url,
    filePath,
    cancelToken: cancelToken,
    onReceiveProgress: onProgress,
  );
  return filePath;
}

Future<void> openLocalFile(String filePath) async {
  await OpenFilex.open(filePath);
}

Future<void> shareLocalFile({
  required String filePath,
  required String filename,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(filePath, name: filename)],
      text: 'Converted with Convertly: $filename',
    ),
  );
}
