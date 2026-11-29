import 'dart:async';

import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Abstracts file and photo picking so UI can be tested cleanly without platform plugins.
abstract interface class FilePickerService {
  Future<FilePickOutcome> pickAnyFile();
  Future<FilePickOutcome> pickPhoto();
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  });
}

class DeviceFilePickerService implements FilePickerService {
  DeviceFilePickerService({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  @override
  Future<FilePickOutcome> pickAnyFile() async {
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) {
        return const FilePickCancelled();
      }
      final picked = files.first;
      final sizeBytes = await picked.length() ?? 0;
      final header = await _readHeader(picked);
      final ext = FileFormatUtils.extractExtension(picked.name);
      final mimeType = _mimeForExtension(ext);

      return FilePickSuccess(
        PickedFileInfo(
          filename: picked.name,
          sizeBytes: sizeBytes,
          declaredExtension: ext,
          headerBytes: header,
          contentType: mimeType,
          openStream: () =>
              picked.readAsByteStream().map((chunk) => chunk.toList()),
        ),
      );
    } on PlatformException catch (e) {
      if (_isPermissionError(e)) {
        return const FilePickPermissionDenied(sourceName: 'files');
      }
      return FilePickFailure(e.message ?? 'Could not open file picker.');
    } on Object {
      return const FilePickFailure('Could not open file picker.');
    }
  }

  @override
  Future<FilePickOutcome> pickPhoto() async {
    try {
      final xfile = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (xfile == null) {
        return const FilePickCancelled();
      }
      final length = await xfile.length();
      final header = await _readXFileHeader(xfile);
      final ext = FileFormatUtils.extractExtension(xfile.name);
      final mimeType = xfile.mimeType ?? _mimeForExtension(ext);

      return FilePickSuccess(
        PickedFileInfo(
          filename: xfile.name,
          sizeBytes: length,
          declaredExtension: ext,
          headerBytes: header,
          contentType: mimeType,
          openStream: () => xfile.openRead().map((chunk) => chunk.toList()),
        ),
      );
    } on PlatformException catch (e) {
      if (_isPermissionError(e)) {
        return const FilePickPermissionDenied(sourceName: 'Photos');
      }
      return FilePickFailure(e.message ?? 'Could not open photo library.');
    } on Object {
      return const FilePickFailure('Could not open photo library.');
    }
  }

  @override
  Future<MultiFilePickOutcome> pickMultipleFiles({
    List<String>? allowedExtensions,
  }) async {
    try {
      final cleanExts = allowedExtensions
          ?.map((e) => e.toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
          .where((e) => e.isNotEmpty)
          .toList();
      final files = await FilePicker.pickFiles(
        type: (cleanExts != null && cleanExts.isNotEmpty)
            ? FileType.custom
            : FileType.any,
        allowedExtensions: (cleanExts != null && cleanExts.isNotEmpty)
            ? cleanExts
            : null,
      );
      if (files.isEmpty) {
        return const MultiFilePickCancelled();
      }
      final results = <PickedFileInfo>[];
      for (final picked in files) {
        final sizeBytes = await picked.length() ?? 0;
        final header = await _readHeader(picked);
        final ext = FileFormatUtils.extractExtension(picked.name);
        results.add(
          PickedFileInfo(
            filename: picked.name,
            sizeBytes: sizeBytes,
            declaredExtension: ext,
            headerBytes: header,
            contentType: _mimeForExtension(ext),
            openStream: () =>
                picked.readAsByteStream().map((chunk) => chunk.toList()),
          ),
        );
      }
      return MultiFilePickSuccess(results);
    } on PlatformException catch (e) {
      if (_isPermissionError(e)) {
        return const MultiFilePickPermissionDenied(sourceName: 'files');
      }
      return MultiFilePickFailure(e.message ?? 'Could not open file picker.');
    } on Object {
      return const MultiFilePickFailure('Could not open file picker.');
    }
  }

  Future<List<int>> _readHeader(PlatformFile file) async {
    final collected = <int>[];
    await for (final chunk in file.readAsByteStream()) {
      for (final b in chunk) {
        collected.add(b);
        if (collected.length >= 16) return collected;
      }
    }
    return collected;
  }

  Future<List<int>> _readXFileHeader(XFile file) async {
    final collected = <int>[];
    await for (final chunk in file.openRead(0, 16)) {
      collected.addAll(chunk);
      if (collected.length >= 16) break;
    }
    return collected.take(16).toList();
  }

  bool _isPermissionError(PlatformException e) {
    final code = e.code.toLowerCase();
    return code.contains('permission') ||
        code.contains('denied') ||
        code.contains('photo_access');
  }

  static String _mimeForExtension(String ext) {
    return switch (ext.toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'tiff' || 'tif' => 'image/tiff',
      'heic' || 'heif' => 'image/heic',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'csv' => 'text/csv',
      'json' => 'application/json',
      'xml' => 'application/xml',
      'yaml' || 'yml' => 'application/yaml',
      'txt' => 'text/plain',
      'md' => 'text/markdown',
      'html' || 'htm' => 'text/html',
      'rtf' => 'application/rtf',
      'epub' => 'application/epub+zip',
      _ => 'application/octet-stream',
    };
  }
}
