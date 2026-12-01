import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

FileSaverPlatform createFileSaverPlatform() => _IoFileSaverPlatform();

class _IoFileSaverPlatform implements FileSaverPlatform {
  static const MethodChannel _channel = MethodChannel(
    'com.convertly.convertly_mobile/file_saver',
  );

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    if (Platform.isAndroid) {
      return _saveOnAndroid(
        tempFilePath: tempFilePath,
        displayName: displayName,
        mimeType: mimeType,
      );
    }
    return _saveToDirectory(
      tempFilePath: tempFilePath,
      displayName: displayName,
    );
  }

  Future<SavedFile> _saveOnAndroid({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'saveFile',
        <String, dynamic>{
          'tempPath': tempFilePath,
          'displayName': displayName,
          'mimeType': mimeType,
        },
      );
      if (result == null) {
        throw const StorageUnavailableError();
      }
      return SavedFile(
        displayLocation:
            (result['displayLocation'] as String?) ?? 'Downloads/Convertly',
        uri: (result['uri'] as String?) ?? '',
        name: (result['name'] as String?) ?? displayName,
        sizeBytes: (result['sizeBytes'] as int?) ?? 0,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<SavedFile> _saveToDirectory({
    required String tempFilePath,
    required String displayName,
  }) async {
    final source = File(tempFilePath);
    if (!source.existsSync()) {
      throw const LocalUnreadableFileError();
    }

    Directory baseDir;
    String displayLocation;
    try {
      if (Platform.isIOS) {
        baseDir = await getApplicationDocumentsDirectory();
        displayLocation = 'Files > Convertly';
      } else {
        baseDir =
            (await getDownloadsDirectory()) ??
            await getApplicationDocumentsDirectory();
        displayLocation = 'Downloads/Convertly';
      }
    } on Object {
      throw const StorageUnavailableError();
    }

    final targetDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}Convertly',
    );
    try {
      if (!targetDir.existsSync()) {
        await targetDir.create(recursive: true);
      }
    } on FileSystemException catch (e) {
      throw _mapFileSystemException(e);
    }

    final finalName = DeviceFileSaver.resolveCollision(
      displayName,
      (candidate) =>
          File('${targetDir.path}${Platform.pathSeparator}$candidate')
              .existsSync(),
    );
    final destFile = File(
      '${targetDir.path}${Platform.pathSeparator}$finalName',
    );

    IOSink? sink;
    try {
      sink = destFile.openWrite();
      await sink.addStream(source.openRead());
      await sink.flush();
      await sink.close();
      sink = null;
      final size = await destFile.length();
      return SavedFile(
        displayLocation: displayLocation,
        uri: destFile.path,
        name: finalName,
        sizeBytes: size,
      );
    } on FileSystemException catch (e) {
      await _safeCloseAndDelete(sink, destFile);
      throw _mapFileSystemException(e);
    } on Object {
      await _safeCloseAndDelete(sink, destFile);
      throw const StorageUnavailableError();
    }
  }

  Future<void> _safeCloseAndDelete(IOSink? sink, File destFile) async {
    try {
      await sink?.close();
    } on Object {
      // Ignore close error during cleanup.
    }
    try {
      if (destFile.existsSync()) {
        await destFile.delete();
      }
    } on Object {
      // Ignore delete error during cleanup.
    }
  }

  @override
  Future<void> openFile({
    required String uri,
    String? mimeType,
  }) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('openFile', <String, dynamic>{
          'uri': uri,
          'mimeType': mimeType,
        });
      } on PlatformException catch (e) {
        throw _mapPlatformException(e);
      }
      return;
    }

    final result = await OpenFilex.open(uri, type: mimeType);
    switch (result.type) {
      case ResultType.done:
        return;
      case ResultType.noAppToOpen:
        throw const ValidationError(
          friendlyMessage: 'No app on your device can open this file type.',
          nextAction: 'Share the file or install a compatible viewer.',
        );
      case ResultType.fileNotFound:
        throw const LocalUnreadableFileError();
      case ResultType.permissionDenied:
        throw const StoragePermissionDeniedError();
      case ResultType.error:
        throw const StorageUnavailableError();
    }
  }

  @override
  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  }) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('shareFile', <String, dynamic>{
          'uri': uri,
          'name': name,
          'mimeType': mimeType,
        });
      } on PlatformException catch (e) {
        throw _mapPlatformException(e);
      }
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(uri, name: name, mimeType: mimeType)],
        text: 'Converted with Convertly: $name',
      ),
    );
  }

  AppError _mapPlatformException(PlatformException e) {
    return switch (e.code) {
      'STORAGE_FULL' => const StorageFullError(),
      'PERMISSION_DENIED' => const StoragePermissionDeniedError(),
      'FILE_NOT_FOUND' => const LocalUnreadableFileError(),
      'NO_APP_FOUND' => const ValidationError(
        friendlyMessage: 'No app on your device can open this file type.',
        nextAction: 'Share the file or install a compatible viewer.',
      ),
      _ => const StorageUnavailableError(),
    };
  }

  AppError _mapFileSystemException(FileSystemException e) {
    final code = e.osError?.errorCode;
    // 28 = ENOSPC (POSIX), 112 = ERROR_DISK_FULL (Windows)
    if (code == 28 || code == 112) {
      return const StorageFullError();
    }
    // 13 = EACCES (POSIX), 5 = ERROR_ACCESS_DENIED (Windows)
    if (code == 13 || code == 5) {
      return const StoragePermissionDeniedError();
    }
    return const StorageUnavailableError();
  }
}
