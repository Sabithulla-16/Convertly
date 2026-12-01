import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:share_plus/share_plus.dart';

FileSaverPlatform createFileSaverPlatform() => _WebFileSaverPlatform();

class _WebFileSaverPlatform implements FileSaverPlatform {
  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    return SavedFile(
      displayLocation: 'Downloads/Convertly',
      uri: tempFilePath,
      name: displayName,
      sizeBytes: 0,
    );
  }

  @override
  Future<void> openFile({
    required String uri,
    String? mimeType,
  }) async {}

  @override
  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  }) async {
    await SharePlus.instance.share(
      ShareParams(text: 'Converted with Convertly: $name'),
    );
  }
}
