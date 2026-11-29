import 'dart:js_interop';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages, transitive web interop for browser downloads
import 'package:web/web.dart' as web;

typedef DownloadProgressCallback =
    void Function(int receivedBytes, int totalBytes);

Future<String> downloadToDevice({
  required Dio dio,
  required String url,
  required String filename,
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
  return 'browser-download://$filename';
}

Future<void> openLocalFile(String filePath) async {
  // Browser handles opening downloaded files natively.
}

Future<void> shareLocalFile({
  required String filePath,
  required String filename,
}) async {
  await SharePlus.instance.share(
    ShareParams(text: 'Converted with Convertly: $filename'),
  );
}
