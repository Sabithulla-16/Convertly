import 'dart:convert';
import 'dart:io';

import 'package:convertly_mobile/features/scanner/domain/scan_record.dart';
import 'package:path_provider/path_provider.dart';

/// Local JSON store for up to [maxRecords] recent scans and their thumbnails.
/// Removing a record never deletes the user's saved output file.
class ScanRecordStore {
  ScanRecordStore({
    Future<Directory> Function()? supportDirProvider,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory;

  static const int maxRecords = 30;
  static const String _storeFileName = 'recent_scans.json';
  static const String _thumbsDirName = 'scan_thumbs';

  final Future<Directory> Function() _supportDirProvider;

  Future<File> _storeFile() async {
    final dir = await _supportDirProvider();
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$_storeFileName');
  }

  Future<Directory> _thumbsDir() async {
    final dir = await _supportDirProvider();
    final thumbs = Directory(
      '${dir.path}${Platform.pathSeparator}$_thumbsDirName',
    );
    if (!thumbs.existsSync()) {
      await thumbs.create(recursive: true);
    }
    return thumbs;
  }

  Future<List<ScanRecord>> loadRecords() async {
    try {
      final file = await _storeFile();
      if (!file.existsSync()) return const [];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final records = <ScanRecord>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final rec = ScanRecord.fromJson(item);
          if (rec.id.isNotEmpty) records.add(rec);
        }
      }
      return records;
    } on Object {
      // Corrupt JSON -> return empty list gracefully.
      return const [];
    }
  }

  Future<List<ScanRecord>> addRecord(
    ScanRecord record, {
    String? sourceThumbPath,
  }) async {
    final existing = List<ScanRecord>.from(await loadRecords());

    var savedThumbPath = record.thumbnailPath;
    if (sourceThumbPath != null && File(sourceThumbPath).existsSync()) {
      try {
        final thumbs = await _thumbsDir();
        final dest = '${thumbs.path}${Platform.pathSeparator}${record.id}.jpg';
        await File(sourceThumbPath).copy(dest);
        savedThumbPath = dest;
      } on Object {
        // Best-effort thumbnail copy.
      }
    }

    final updatedRecord = ScanRecord(
      id: record.id,
      name: record.name,
      format: record.format,
      pageCount: record.pageCount,
      sizeBytes: record.sizeBytes,
      createdAt: record.createdAt,
      uri: record.uri,
      displayLocation: record.displayLocation,
      thumbnailPath: savedThumbPath,
    );

    existing
      ..removeWhere((r) => r.id == record.id)
      ..insert(0, updatedRecord);

    while (existing.length > maxRecords) {
      final removed = existing.removeLast();
      await _deleteThumbQuietly(removed.thumbnailPath);
    }

    await _writeRecords(existing);
    return existing;
  }

  /// Removes [id] from the recent scans list and deletes its cached thumbnail,
  /// without deleting the saved document file.
  Future<List<ScanRecord>> removeRecord(String id) async {
    final existing = List<ScanRecord>.from(await loadRecords());
    final toRemove = existing.where((r) => r.id == id).toList();
    existing.removeWhere((r) => r.id == id);
    for (final rec in toRemove) {
      await _deleteThumbQuietly(rec.thumbnailPath);
    }
    await _writeRecords(existing);
    return existing;
  }

  Future<void> _writeRecords(List<ScanRecord> records) async {
    final file = await _storeFile();
    final payload = jsonEncode(records.map((r) => r.toJson()).toList());
    await file.writeAsString(payload, flush: true);
  }

  Future<void> _deleteThumbQuietly(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } on Object {
      // Ignore cleanup errors.
    }
  }
}
