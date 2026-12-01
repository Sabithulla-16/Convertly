import 'dart:js_interop';
import 'dart:typed_data';

import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:dio/dio.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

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
  final response = await dio.get<List<int>>(
    url,
    cancelToken: cancelToken,
    options: Options(responseType: ResponseType.bytes),
    onReceiveProgress: onProgress,
  );
  final bytes = Uint8List.fromList(response.data ?? const []);
  final blob = web.Blob([bytes.toJS].toJS);
  final blobUrl = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = blobUrl
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor
    ..click()
    ..remove();
  web.URL.revokeObjectURL(blobUrl);
  return SavedFile(
    displayLocation: 'Downloads/Convertly',
    uri: 'browser-download://$filename',
    name: filename,
    sizeBytes: bytes.length,
  );
}

Future<void> openLocalFile({
  required FileSaver fileSaver,
  required SavedFile savedFile,
  String? mimeType,
}) async {
  // Browser handles opening downloaded files natively.
}

Future<void> shareLocalFile({
  required FileSaver fileSaver,
  required SavedFile savedFile,
  String? mimeType,
}) async {
  await SharePlus.instance.share(
    ShareParams(text: 'Converted with Convertly: ${savedFile.name}'),
  );
}
