import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:crypto/crypto.dart';

/// Pure-Dart PDF manipulation converter for merge, split, extract, rotate,
/// protect (RC4-128), and unlock.
///
/// Passwords are kept strictly in memory during execution and never logged or
/// persisted to disk.
abstract final class LocalPdfOpsConverter {
  static Future<LocalIsolateCompleted> merge(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    final total = request.inputPaths.length;
    if (total < 2) {
      throw const ValidationError(
        friendlyMessage: 'Select at least 2 PDF files to merge.',
        nextAction: 'Add another PDF and try again.',
      );
    }

    final docs = <_ParsedPdf>[];
    for (var i = 0; i < total; i++) {
      onProgress(i, total, (i / total) * 0.5);
      final bytes = await File(request.inputPaths[i]).readAsBytes();
      docs.add(_ParsedPdf.parse(bytes));
    }

    final mergedBytes = _buildMergedPdf(docs);
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(mergedBytes, flush: true);
    onProgress(total, total, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: mergedBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> split(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.1);
    final bytes = await File(request.inputPaths.first).readAsBytes();
    final doc = _ParsedPdf.parse(bytes);
    final pageCount = doc.pageObjectIds.length;

    final rangesText = request.options['ranges_text']?.toString().trim() ?? '';
    final groups = _resolveSplitGroups(rangesText, pageCount);

    final archive = Archive();
    for (var i = 0; i < groups.length; i++) {
      onProgress(i, groups.length, (i + 1) / groups.length);
      final partBytes = _buildSubsetPdf(doc, groups[i]);
      final entryName = 'part_${i + 1}.pdf';
      archive.addFile(ArchiveFile(entryName, partBytes.length, partBytes));
    }

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw const JobFailedError(
        friendlyMessage: 'Could not create the split ZIP archive.',
        nextAction: 'Try again with a different PDF.',
      );
    }

    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(zipBytes, flush: true);
    onProgress(groups.length, groups.length, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: zipBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> extract(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final bytes = await File(request.inputPaths.first).readAsBytes();
    final doc = _ParsedPdf.parse(bytes);
    final pageCount = doc.pageObjectIds.length;

    final pagesText = request.options['pages']?.toString().trim() ?? '';
    if (pagesText.isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'Enter the pages to extract.',
        nextAction: 'For example: 1-3, 5',
      );
    }

    final List<int> pages;
    try {
      pages = PageRangeParser.parse(pagesText, totalPages: pageCount);
    } on FormatException catch (e) {
      throw ValidationError(
        friendlyMessage: e.message,
        nextAction: 'Enter pages between 1 and $pageCount.',
      );
    }

    final outBytes = _buildSubsetPdf(doc, pages);
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(outBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: outBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> rotate(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final bytes = await File(request.inputPaths.first).readAsBytes();
    final doc = _ParsedPdf.parse(bytes);
    final pageCount = doc.pageObjectIds.length;

    final angle = _asInt(request.options['angle']) ?? 90;
    final pagesText = request.options['pages']?.toString().trim() ?? '';
    final Set<int> targetPages;
    if (pagesText.isEmpty) {
      targetPages = List<int>.generate(pageCount, (i) => i + 1).toSet();
    } else {
      try {
        targetPages = PageRangeParser.parse(
          pagesText,
          totalPages: pageCount,
        ).toSet();
      } on FormatException catch (e) {
        throw ValidationError(
          friendlyMessage: e.message,
          nextAction: 'Enter pages between 1 and $pageCount.',
        );
      }
    }

    if (targetPages.isEmpty) {
      throw ValidationError(
        friendlyMessage: 'No valid pages matched "$pagesText".',
        nextAction: 'Enter pages between 1 and $pageCount.',
      );
    }

    final outBytes = _buildRotatedPdf(doc, targetPages, angle);
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(outBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: outBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> protect(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final password = request.options['password']?.toString() ?? '';
    if (password.isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'A password is required to protect this PDF.',
        nextAction: 'Enter a password and try again.',
      );
    }

    final bytes = await File(request.inputPaths.first).readAsBytes();
    final doc = _ParsedPdf.parse(bytes);
    if (doc.isEncrypted) {
      throw const ValidationError(
        friendlyMessage: 'This PDF is already password-protected.',
        nextAction: 'Unlock it first before setting a new password.',
      );
    }

    final outBytes = _buildEncryptedPdf(doc, password);
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(outBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: outBytes.length,
    );
  }

  static Future<LocalIsolateCompleted> unlock(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.2);
    final password = request.options['password']?.toString() ?? '';
    if (password.isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'Enter the password to unlock this PDF.',
        nextAction: 'Provide the current PDF password and try again.',
      );
    }

    final bytes = await File(request.inputPaths.first).readAsBytes();
    final doc = _ParsedPdf.parse(bytes, allowEncrypted: true);
    if (!doc.isEncrypted) {
      final outFile = File(request.outputPath);
      await outFile.writeAsBytes(bytes, flush: true);
      onProgress(1, 1, 1);
      return LocalIsolateCompleted(
        outputPath: outFile.path,
        outputSizeBytes: bytes.length,
      );
    }

    final outBytes = _buildUnlockedPdf(doc, password);
    final outFile = File(request.outputPath);
    await outFile.writeAsBytes(outBytes, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: outBytes.length,
    );
  }

  static List<List<int>> _resolveSplitGroups(String rangesText, int pageCount) {
    if (rangesText.isEmpty) {
      return [
        for (var p = 1; p <= pageCount; p++) [p],
      ];
    }
    final groups = <List<int>>[];
    for (final segment in rangesText.split(',')) {
      final trimmed = segment.trim();
      if (trimmed.isEmpty) continue;
      try {
        final pages = PageRangeParser.parse(trimmed, totalPages: pageCount);
        groups.add(pages);
      } on FormatException catch (e) {
        throw ValidationError(
          friendlyMessage: e.message,
          nextAction: 'Enter ranges between 1 and $pageCount.',
        );
      }
    }
    if (groups.isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'No valid page ranges were provided.',
        nextAction: 'Leave empty to split every page, or enter e.g. 1-2, 3-4.',
      );
    }
    return groups;
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  // ---------------------------------------------------------------------------
  // Pure-Dart PDF Builders (Merge, Subset, Rotate, RC4-128 Protect/Unlock)
  // ---------------------------------------------------------------------------

  static Uint8List _buildMergedPdf(List<_ParsedPdf> docs) {
    final writer = _PdfWriter();
    const catalogId = 1;
    const pagesId = 2;
    var nextId = 3;

    final allPageIds = <int>[];
    final bodyObjects = <int, Uint8List>{};

    for (final doc in docs) {
      final idMap = <int, int>{};
      for (final oldId in doc.objects.keys) {
        if (oldId == doc.catalogId || oldId == doc.pagesRootId) continue;
        idMap[oldId] = nextId++;
      }

      for (final entry in doc.objects.entries) {
        final oldId = entry.key;
        if (oldId == doc.catalogId || oldId == doc.pagesRootId) continue;
        final newId = idMap[oldId]!;
        var remapped = _remapReferences(entry.value, idMap);
        if (doc.pageObjectIds.contains(oldId)) {
          remapped = _replaceParentRef(remapped, pagesId);
          allPageIds.add(newId);
        }
        bodyObjects[newId] = remapped;
      }
    }

    bodyObjects[catalogId] = Uint8List.fromList(
      latin1.encode('<< /Type /Catalog /Pages $pagesId 0 R >>'),
    );
    final kidsStr = allPageIds.map((id) => '$id 0 R').join(' ');
    bodyObjects[pagesId] = Uint8List.fromList(
      latin1.encode(
        '<< /Type /Pages /Kids [ $kidsStr ] /Count ${allPageIds.length} >>',
      ),
    );

    return writer.assemble(catalogId: catalogId, objects: bodyObjects);
  }

  static Uint8List _buildSubsetPdf(_ParsedPdf doc, List<int> oneBasedPages) {
    final selectedPageIds = <int>[];
    for (final pageNum in oneBasedPages) {
      if (pageNum < 1 || pageNum > doc.pageObjectIds.length) {
        throw ValidationError(
          friendlyMessage: 'Page $pageNum is out of range.',
          nextAction: 'Choose pages between 1 and ${doc.pageObjectIds.length}.',
        );
      }
      selectedPageIds.add(doc.pageObjectIds[pageNum - 1]);
    }

    // Collect reachable objects from selected pages.
    final needed = <int>{};
    final queue = <int>[...selectedPageIds];
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      if (!needed.add(id)) continue;
      final objBytes = doc.objects[id];
      if (objBytes == null) continue;
      for (final ref in _extractRefs(objBytes)) {
        if (ref != doc.pagesRootId &&
            ref != doc.catalogId &&
            !doc.pageObjectIds.contains(ref)) {
          queue.add(ref);
        }
      }
    }

    const catalogId = 1;
    const pagesId = 2;
    var nextId = 3;
    final idMap = <int, int>{};
    for (final oldId in needed) {
      idMap[oldId] = nextId++;
    }

    final bodyObjects = <int, Uint8List>{};
    final newPageIds = <int>[];
    for (final oldId in selectedPageIds) {
      newPageIds.add(idMap[oldId]!);
    }

    for (final oldId in needed) {
      final newId = idMap[oldId]!;
      var remapped = _remapReferences(doc.objects[oldId]!, idMap);
      if (selectedPageIds.contains(oldId)) {
        remapped = _replaceParentRef(remapped, pagesId);
      }
      bodyObjects[newId] = remapped;
    }

    bodyObjects[catalogId] = Uint8List.fromList(
      latin1.encode('<< /Type /Catalog /Pages $pagesId 0 R >>'),
    );
    final kidsStr = newPageIds.map((id) => '$id 0 R').join(' ');
    bodyObjects[pagesId] = Uint8List.fromList(
      latin1.encode(
        '<< /Type /Pages /Kids [ $kidsStr ] /Count ${newPageIds.length} >>',
      ),
    );

    return _PdfWriter().assemble(catalogId: catalogId, objects: bodyObjects);
  }

  static Uint8List _buildRotatedPdf(
    _ParsedPdf doc,
    Set<int> targetPages,
    int deltaAngle,
  ) {
    final updated = Map<int, Uint8List>.from(doc.objects);
    for (var i = 0; i < doc.pageObjectIds.length; i++) {
      if (!targetPages.contains(i + 1)) continue;
      final pageId = doc.pageObjectIds[i];
      final raw = latin1.decode(updated[pageId]!);
      final match = RegExp(r'/Rotate\s+(-?\d+)').firstMatch(raw);
      final currentAngle = match != null ? int.parse(match.group(1)!) : 0;
      final nextAngle = ((currentAngle + deltaAngle) % 360 + 360) % 360;
      final replaced = match != null
          ? raw.replaceFirst(
              RegExp(r'/Rotate\s+-?\d+'),
              '/Rotate $nextAngle',
            )
          : raw.replaceFirst('>>', ' /Rotate $nextAngle >>');
      updated[pageId] = Uint8List.fromList(latin1.encode(replaced));
    }
    return _PdfWriter().assemble(
      catalogId: doc.catalogId,
      objects: updated,
    );
  }

  static Uint8List _buildEncryptedPdf(_ParsedPdf doc, String password) {
    final fileId = md5
        .convert(
          utf8.encode('${DateTime.now().microsecondsSinceEpoch}_convertly'),
        )
        .bytes;
    final fileIdBytes = Uint8List.fromList(fileId);

    const permissions =
        -4; // Allow printing & copying, require password to open.
    final ownerKey = _computeOwnerKeyR3(password, password);
    final encKey = _computeEncryptionKeyR3(
      password: password,
      ownerKey: ownerKey,
      permissions: permissions,
      fileId: fileIdBytes,
    );
    final userKey = _computeUserKeyR3(encKey, fileIdBytes);

    final encryptedObjects = <int, Uint8List>{};
    for (final entry in doc.objects.entries) {
      encryptedObjects[entry.key] = _rc4TransformObject(
        objId: entry.key,
        gen: 0,
        rawObject: entry.value,
        baseKey: encKey,
      );
    }

    final maxId = doc.objects.keys.fold<int>(0, (m, id) => id > m ? id : m);
    final encryptObjId = maxId + 1;
    final oHex = _toHex(ownerKey);
    final uHex = _toHex(userKey);
    encryptedObjects[encryptObjId] = Uint8List.fromList(
      latin1.encode(
        '<< /Filter /Standard /V 2 /R 3 /Length 128 /P $permissions /O <$oHex> /U <$uHex> >>',
      ),
    );

    final idHex = _toHex(fileIdBytes);
    return _PdfWriter().assemble(
      catalogId: doc.catalogId,
      objects: encryptedObjects,
      encryptId: encryptObjId,
      fileIdHex: idHex,
    );
  }

  static Uint8List _buildUnlockedPdf(_ParsedPdf doc, String password) {
    final encDict = doc.encryptDict;
    if (encDict == null) {
      throw const JobFailedError(
        friendlyMessage: 'Could not read encryption metadata from this PDF.',
        nextAction: 'Try another PDF file.',
      );
    }
    final v = (encDict['V'] as int?) ?? 0;
    final r = (encDict['R'] as int?) ?? 0;
    if (v > 2 || r > 3) {
      throw const JobFailedError(
        friendlyMessage:
            'This PDF uses AES encryption that cannot be unlocked offline.',
        nextAction: 'Choose another file or unlock it on desktop.',
      );
    }

    final oBytes = encDict['O']! as Uint8List;
    final uBytes = encDict['U']! as Uint8List;
    final pVal = encDict['P']! as int;
    final keyLenBytes =
        ((encDict['Length'] as int?) ?? (r == 3 ? 128 : 40)) ~/ 8;
    final fileId = doc.fileIdBytes ?? Uint8List(16);

    final key = _deriveAndVerifyKey(
      password: password,
      oBytes: oBytes,
      uBytes: uBytes,
      permissions: pVal,
      fileId: fileId,
      revision: r,
      keyLenBytes: keyLenBytes,
    );
    if (key == null) {
      throw const ValidationError(
        friendlyMessage: 'The PDF password is incorrect.',
        nextAction: 'Enter the correct password and try again.',
      );
    }

    final decrypted = <int, Uint8List>{};
    for (final entry in doc.objects.entries) {
      if (entry.key == doc.encryptObjId) continue;
      decrypted[entry.key] = _rc4TransformObject(
        objId: entry.key,
        gen: 0,
        rawObject: entry.value,
        baseKey: key,
      );
    }

    return _PdfWriter().assemble(
      catalogId: doc.catalogId,
      objects: decrypted,
    );
  }

  // ---------------------------------------------------------------------------
  // PDF Standard Security Handler (R=2 / R=3, RC4)
  // ---------------------------------------------------------------------------

  static const List<int> _pdfPadding = [
    0x28,
    0xBF,
    0x4E,
    0x5E,
    0x4E,
    0x75,
    0x8A,
    0x41,
    0x64,
    0x00,
    0x4E,
    0x56,
    0xFF,
    0xFA,
    0x01,
    0x08,
    0x2E,
    0x2E,
    0x00,
    0xB6,
    0xD0,
    0x68,
    0x3E,
    0x80,
    0x2F,
    0x0C,
    0xA9,
    0xFE,
    0x64,
    0x53,
    0x69,
    0x7A,
  ];

  static Uint8List _padPassword(String password) {
    final bytes = latin1.encode(password);
    final out = Uint8List(32);
    final copyLen = bytes.length > 32 ? 32 : bytes.length;
    out.setRange(0, copyLen, bytes);
    if (copyLen < 32) {
      out.setRange(copyLen, 32, _pdfPadding);
    }
    return out;
  }

  static Uint8List _computeOwnerKeyR3(String ownerPass, String userPass) {
    var digest = Uint8List.fromList(md5.convert(_padPassword(ownerPass)).bytes);
    for (var i = 0; i < 50; i++) {
      digest = Uint8List.fromList(md5.convert(digest).bytes);
    }
    var result = _rc4(digest.sublist(0, 16), _padPassword(userPass));
    for (var i = 1; i <= 19; i++) {
      final k = Uint8List.fromList([
        for (final b in digest.sublist(0, 16)) b ^ i,
      ]);
      result = _rc4(k, result);
    }
    return result;
  }

  static Uint8List _computeEncryptionKeyR3({
    required String password,
    required Uint8List ownerKey,
    required int permissions,
    required Uint8List fileId,
    int revision = 3,
    int keyLenBytes = 16,
  }) {
    final buf = BytesBuilder()
      ..add(_padPassword(password))
      ..add(ownerKey)
      ..add([
        permissions & 0xFF,
        (permissions >> 8) & 0xFF,
        (permissions >> 16) & 0xFF,
        (permissions >> 24) & 0xFF,
      ])
      ..add(fileId);
    var digest = Uint8List.fromList(md5.convert(buf.toBytes()).bytes);
    if (revision >= 3) {
      for (var i = 0; i < 50; i++) {
        digest = Uint8List.fromList(
          md5.convert(digest.sublist(0, keyLenBytes)).bytes,
        );
      }
    }
    return Uint8List.fromList(digest.sublist(0, keyLenBytes));
  }

  static Uint8List _computeUserKeyR3(Uint8List encKey, Uint8List fileId) {
    final buf = BytesBuilder()
      ..add(_pdfPadding)
      ..add(fileId);
    final hash = Uint8List.fromList(md5.convert(buf.toBytes()).bytes);
    var result = _rc4(encKey, hash);
    for (var i = 1; i <= 19; i++) {
      final k = Uint8List.fromList([for (final b in encKey) b ^ i]);
      result = _rc4(k, result);
    }
    return Uint8List.fromList([...result, ...List<int>.filled(16, 0)]);
  }

  static Uint8List? _deriveAndVerifyKey({
    required String password,
    required Uint8List oBytes,
    required Uint8List uBytes,
    required int permissions,
    required Uint8List fileId,
    required int revision,
    required int keyLenBytes,
  }) {
    final candidate = _computeEncryptionKeyR3(
      password: password,
      ownerKey: oBytes,
      permissions: permissions,
      fileId: fileId,
      revision: revision,
      keyLenBytes: keyLenBytes,
    );
    if (revision == 2) {
      final expectedU = _rc4(candidate, Uint8List.fromList(_pdfPadding));
      if (_bytesEqual(expectedU, uBytes)) return candidate;
    } else {
      final expectedU = _computeUserKeyR3(candidate, fileId);
      if (_bytesEqual(expectedU.sublist(0, 16), uBytes.sublist(0, 16))) {
        return candidate;
      }
    }
    return null;
  }

  static Uint8List _objectKey(int objId, int gen, Uint8List baseKey) {
    final buf = BytesBuilder()
      ..add(baseKey)
      ..add([
        objId & 0xFF,
        (objId >> 8) & 0xFF,
        (objId >> 16) & 0xFF,
        gen & 0xFF,
        (gen >> 8) & 0xFF,
      ]);
    final digest = md5.convert(buf.toBytes()).bytes;
    final len = (baseKey.length + 5).clamp(1, 16);
    return Uint8List.fromList(digest.sublist(0, len));
  }

  static Uint8List _rc4TransformObject({
    required int objId,
    required int gen,
    required Uint8List rawObject,
    required Uint8List baseKey,
  }) {
    final key = _objectKey(objId, gen, baseKey);
    final str = latin1.decode(rawObject);
    final streamIdx = str.indexOf('stream');
    if (streamIdx == -1) {
      return rawObject;
    }
    final endStreamIdx = str.lastIndexOf('endstream');
    if (endStreamIdx == -1 || endStreamIdx <= streamIdx) {
      return rawObject;
    }

    var dataStart = streamIdx + 6;
    if (dataStart < rawObject.length && rawObject[dataStart] == 0x0D) {
      dataStart++;
    }
    if (dataStart < rawObject.length && rawObject[dataStart] == 0x0A) {
      dataStart++;
    }
    var dataEnd = endStreamIdx;
    if (dataEnd > dataStart && rawObject[dataEnd - 1] == 0x0A) {
      dataEnd--;
    }
    if (dataEnd > dataStart && rawObject[dataEnd - 1] == 0x0D) {
      dataEnd--;
    }

    final transformedStream = _rc4(
      key,
      Uint8List.sublistView(rawObject, dataStart, dataEnd),
    );
    final out = BytesBuilder()
      ..add(Uint8List.sublistView(rawObject, 0, dataStart))
      ..add(transformedStream)
      ..add(Uint8List.sublistView(rawObject, dataEnd));
    return out.toBytes();
  }

  static Uint8List _rc4(Uint8List key, Uint8List data) {
    final s = List<int>.generate(256, (i) => i);
    var j = 0;
    for (var i = 0; i < 256; i++) {
      j = (j + s[i] + key[i % key.length]) & 0xFF;
      final tmp = s[i];
      s[i] = s[j];
      s[j] = tmp;
    }
    final out = Uint8List(data.length);
    var i = 0;
    j = 0;
    for (var k = 0; k < data.length; k++) {
      i = (i + 1) & 0xFF;
      j = (j + s[i]) & 0xFF;
      final tmp = s[i];
      s[i] = s[j];
      s[j] = tmp;
      out[k] = data[k] ^ s[(s[i] + s[j]) & 0xFF];
    }
    return out;
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static String _toHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  // ---------------------------------------------------------------------------
  // Object Reference Helpers
  // ---------------------------------------------------------------------------

  static List<int> _extractRefs(Uint8List objBytes) {
    final text = latin1.decode(objBytes);
    final headerEnd = text.indexOf('stream');
    final dictPart = headerEnd == -1 ? text : text.substring(0, headerEnd);
    return RegExp(
      r'(\d+)\s+0\s+R',
    ).allMatches(dictPart).map((m) => int.parse(m.group(1)!)).toList();
  }

  static Uint8List _remapReferences(Uint8List objBytes, Map<int, int> idMap) {
    final text = latin1.decode(objBytes);
    final streamIdx = text.indexOf('stream');
    final dictPart = streamIdx == -1 ? text : text.substring(0, streamIdx);
    final remappedDict = dictPart.replaceAllMapped(
      RegExp(r'(\d+)\s+0\s+R'),
      (m) {
        final oldId = int.parse(m.group(1)!);
        final newId = idMap[oldId] ?? oldId;
        return '$newId 0 R';
      },
    );
    if (streamIdx == -1) {
      return Uint8List.fromList(latin1.encode(remappedDict));
    }
    final builder = BytesBuilder()
      ..add(latin1.encode(remappedDict))
      ..add(Uint8List.sublistView(objBytes, streamIdx));
    return builder.toBytes();
  }

  static Uint8List _replaceParentRef(Uint8List objBytes, int newParentId) {
    final text = latin1.decode(objBytes);
    final updated = text.replaceFirst(
      RegExp(r'/Parent\s+\d+\s+0\s+R'),
      '/Parent $newParentId 0 R',
    );
    return Uint8List.fromList(latin1.encode(updated));
  }
}

class _ParsedPdf {
  const _ParsedPdf({
    required this.objects,
    required this.catalogId,
    required this.pagesRootId,
    required this.pageObjectIds,
    required this.isEncrypted,
    this.encryptObjId,
    this.encryptDict,
    this.fileIdBytes,
  });

  final Map<int, Uint8List> objects;
  final int catalogId;
  final int pagesRootId;
  final List<int> pageObjectIds;
  final bool isEncrypted;
  final int? encryptObjId;
  final Map<String, Object?>? encryptDict;
  final Uint8List? fileIdBytes;

  // ignore: prefer_constructors_over_static_methods, keeps parsing isolated in a helper method
  static _ParsedPdf parse(Uint8List bytes, {bool allowEncrypted = false}) {
    final text = latin1.decode(bytes);
    if (!text.startsWith('%PDF-')) {
      throw const ValidationError(
        friendlyMessage: 'The selected file is not a valid PDF.',
        nextAction: 'Choose a valid PDF file and try again.',
      );
    }

    final objects = <int, Uint8List>{};
    final objPattern = RegExp(r'(\d+)\s+(\d+)\s+obj\b');
    final matches = objPattern.allMatches(text).toList();
    for (final m in matches) {
      final objId = int.parse(m.group(1)!);
      final bodyStart = m.end;
      final endIdx = text.indexOf('endobj', bodyStart);
      if (endIdx == -1) continue;
      final slice = Uint8List.sublistView(bytes, bodyStart, endIdx);
      objects[objId] = _trimBytes(slice);
    }

    if (objects.isEmpty) {
      throw const JobFailedError(
        friendlyMessage: 'This PDF structure could not be read on-device.',
        nextAction: 'Try another PDF file.',
      );
    }

    final rootMatch = RegExp(r'/Root\s+(\d+)\s+0\s+R').firstMatch(text);
    final encryptMatch = RegExp(r'/Encrypt\s+(\d+)\s+0\s+R').firstMatch(text);
    final isEncrypted = encryptMatch != null;
    if (isEncrypted && !allowEncrypted) {
      throw const ValidationError(
        friendlyMessage: 'This PDF is password-protected.',
        nextAction: 'Unlock the PDF first and try again.',
      );
    }

    final encryptObjId = encryptMatch != null
        ? int.parse(encryptMatch.group(1)!)
        : null;
    final encryptDict =
        (encryptObjId != null && objects.containsKey(encryptObjId))
        ? _parseEncryptDict(latin1.decode(objects[encryptObjId]!))
        : null;

    Uint8List? fileIdBytes;
    final idMatch = RegExp(r'/ID\s*\[\s*<([0-9A-Fa-f]+)>').firstMatch(text);
    if (idMatch != null) {
      fileIdBytes = _fromHex(idMatch.group(1)!);
    }

    var catalogId = rootMatch != null ? int.parse(rootMatch.group(1)!) : -1;
    if (catalogId == -1) {
      for (final entry in objects.entries) {
        if (latin1.decode(entry.value).contains('/Type /Catalog') ||
            latin1.decode(entry.value).contains('/Type/Catalog')) {
          catalogId = entry.key;
          break;
        }
      }
    }

    var pagesRootId = -1;
    if (catalogId != -1 && objects.containsKey(catalogId)) {
      final catText = latin1.decode(objects[catalogId]!);
      final pagesMatch = RegExp(r'/Pages\s+(\d+)\s+0\s+R').firstMatch(catText);
      if (pagesMatch != null) {
        pagesRootId = int.parse(pagesMatch.group(1)!);
      }
    }

    final pageIds = <int>[];
    if (pagesRootId != -1) {
      _collectPages(objects, pagesRootId, pageIds);
    }
    if (pageIds.isEmpty) {
      for (final entry in objects.entries) {
        final t = latin1.decode(entry.value);
        if (RegExp(r'/Type\s*/Page\b').hasMatch(t) &&
            !RegExp(r'/Type\s*/Pages\b').hasMatch(t)) {
          pageIds.add(entry.key);
        }
      }
    }

    if (pageIds.isEmpty) {
      throw const JobFailedError(
        friendlyMessage: 'No pages were found in this PDF.',
        nextAction: 'Try another PDF file.',
      );
    }

    return _ParsedPdf(
      objects: objects,
      catalogId: catalogId,
      pagesRootId: pagesRootId,
      pageObjectIds: pageIds,
      isEncrypted: isEncrypted,
      encryptObjId: encryptObjId,
      encryptDict: encryptDict,
      fileIdBytes: fileIdBytes,
    );
  }

  static void _collectPages(
    Map<int, Uint8List> objects,
    int nodeId,
    List<int> outPages,
  ) {
    final raw = objects[nodeId];
    if (raw == null) return;
    final text = latin1.decode(raw);
    if (RegExp(r'/Type\s*/Pages\b').hasMatch(text)) {
      final kidsMatch = RegExp(r'/Kids\s*\[([^\]]*)\]').firstMatch(text);
      if (kidsMatch != null) {
        final refs = RegExp(r'(\d+)\s+0\s+R').allMatches(kidsMatch.group(1)!);
        for (final r in refs) {
          _collectPages(objects, int.parse(r.group(1)!), outPages);
        }
      }
    } else if (RegExp(r'/Type\s*/Page\b').hasMatch(text)) {
      outPages.add(nodeId);
    }
  }

  static Map<String, Object?> _parseEncryptDict(String text) {
    final v = RegExp(r'/V\s+(\d+)').firstMatch(text)?.group(1);
    final r = RegExp(r'/R\s+(\d+)').firstMatch(text)?.group(1);
    final length = RegExp(r'/Length\s+(\d+)').firstMatch(text)?.group(1);
    final p = RegExp(r'/P\s+(-?\d+)').firstMatch(text)?.group(1);
    final oHex = RegExp(r'/O\s*<([0-9A-Fa-f]+)>').firstMatch(text)?.group(1);
    final uHex = RegExp(r'/U\s*<([0-9A-Fa-f]+)>').firstMatch(text)?.group(1);
    return {
      'V': v != null ? int.parse(v) : 0,
      'R': r != null ? int.parse(r) : 0,
      'Length': length != null ? int.parse(length) : null,
      'P': p != null ? int.parse(p) : -4,
      'O': oHex != null ? _fromHex(oHex) : Uint8List(32),
      'U': uHex != null ? _fromHex(uHex) : Uint8List(32),
    };
  }

  static Uint8List _fromHex(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '');
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static Uint8List _trimBytes(Uint8List bytes) {
    var start = 0;
    var end = bytes.length;
    while (start < end &&
        (bytes[start] == 0x20 ||
            bytes[start] == 0x0A ||
            bytes[start] == 0x0D)) {
      start++;
    }
    while (end > start &&
        (bytes[end - 1] == 0x20 ||
            bytes[end - 1] == 0x0A ||
            bytes[end - 1] == 0x0D)) {
      end--;
    }
    return Uint8List.sublistView(bytes, start, end);
  }
}

class _PdfWriter {
  Uint8List assemble({
    required int catalogId,
    required Map<int, Uint8List> objects,
    int? encryptId,
    String? fileIdHex,
  }) {
    final out = BytesBuilder()
      ..add(latin1.encode('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n'));
    final sortedIds = objects.keys.toList()..sort();
    final maxId = sortedIds.isEmpty ? 0 : sortedIds.last;
    final offsets = <int, int>{};

    for (final id in sortedIds) {
      offsets[id] = out.length;
      out
        ..add(latin1.encode('$id 0 obj\n'))
        ..add(objects[id]!)
        ..add(latin1.encode('\nendobj\n'));
    }

    final xrefOffset = out.length;
    out.add(latin1.encode('xref\n0 ${maxId + 1}\n0000000000 65535 f \n'));
    for (var id = 1; id <= maxId; id++) {
      final offset = offsets[id];
      if (offset != null) {
        out.add(
          latin1.encode('${offset.toString().padLeft(10, '0')} 00000 n \n'),
        );
      } else {
        out.add(latin1.encode('0000000000 65535 f \n'));
      }
    }

    final encryptEntry = encryptId != null ? ' /Encrypt $encryptId 0 R' : '';
    final idEntry = fileIdHex != null ? ' /ID [<$fileIdHex> <$fileIdHex>]' : '';
    out.add(
      latin1.encode(
        'trailer\n<< /Size ${maxId + 1} /Root $catalogId 0 R$encryptEntry$idEntry >>\nstartxref\n$xrefOffset\n%%EOF\n',
      ),
    );
    return out.toBytes();
  }
}
