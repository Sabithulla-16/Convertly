import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFileSaverPlatform implements FileSaverPlatform {
  final String displayLocation = 'Downloads/Convertly';
  AppError? errorToThrow;
  final Map<String, List<int>> storedFiles = {};
  final List<String> openedUris = [];
  final List<String> sharedUris = [];

  @override
  Future<SavedFile> saveFile({
    required String tempFilePath,
    required String displayName,
    required String mimeType,
  }) async {
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final bytes = await File(tempFilePath).readAsBytes();
    final finalName = DeviceFileSaver.resolveCollision(
      displayName,
      storedFiles.containsKey,
    );
    storedFiles[finalName] = bytes;
    final uri = 'content://media/external/downloads/${storedFiles.length}';
    return SavedFile(
      displayLocation: displayLocation,
      uri: uri,
      name: finalName,
      sizeBytes: bytes.length,
    );
  }

  @override
  Future<void> openFile({required String uri, String? mimeType}) async {
    openedUris.add(uri);
  }

  @override
  Future<void> shareFile({
    required String uri,
    required String name,
    String? mimeType,
  }) async {
    sharedUris.add(uri);
  }
}

void main() {
  group('DeviceFileSaver.sanitizeFileName', () {
    test(
      'strips path separators and reserved characters while keeping extension',
      () {
        expect(
          DeviceFileSaver.sanitizeFileName('../../evil:name*?.pdf'),
          'evil_name__.pdf',
        );
        expect(
          DeviceFileSaver.sanitizeFileName(r'folder\my<doc>|1.docx'),
          'my_doc__1.docx',
        );
      },
    );

    test('falls back cleanly on empty or dot-only names', () {
      expect(DeviceFileSaver.sanitizeFileName('   ...   '), 'converted_file');
      expect(DeviceFileSaver.sanitizeFileName(''), 'converted_file');
    });

    test('truncates long names while preserving extension', () {
      final longName = '${'a' * 250}.pdf';
      final sanitized = DeviceFileSaver.sanitizeFileName(longName);
      expect(sanitized.endsWith('.pdf'), isTrue);
      expect(sanitized.length, lessThanOrEqualTo(180));
    });
  });

  group('DeviceFileSaver.resolveCollision', () {
    test('appends (1), (2) when names already exist', () {
      final existing = <String>{'report.pdf', 'report (1).pdf'};
      expect(
        DeviceFileSaver.resolveCollision('report.pdf', existing.contains),
        'report (2).pdf',
      );
      expect(
        DeviceFileSaver.resolveCollision('fresh.pdf', existing.contains),
        'fresh.pdf',
      );
    });

    test('handles files without extension', () {
      final existing = <String>{'readme'};
      expect(
        DeviceFileSaver.resolveCollision('readme', existing.contains),
        'readme (1)',
      );
    });
  });

  group('DeviceFileSaver with fake platform layer', () {
    late Directory tempDir;
    late _FakeFileSaverPlatform fakePlatform;
    late DeviceFileSaver saver;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('file_saver_test_');
      fakePlatform = _FakeFileSaverPlatform();
      saver = DeviceFileSaver(platformAdapter: fakePlatform);
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'saves temp file, resolves collisions, and supports open/share',
      () async {
        final tempFile = File('${tempDir.path}/sample.pdf');
        await tempFile.writeAsBytes([1, 2, 3, 4, 5]);

        final first = await saver.saveFile(
          tempFilePath: tempFile.path,
          displayName: 'my:report?.pdf',
          mimeType: 'application/pdf',
        );
        expect(first.displayLocation, 'Downloads/Convertly');
        expect(first.feedbackMessage, 'Saved to Downloads/Convertly');
        expect(first.name, 'my_report_.pdf');
        expect(first.sizeBytes, 5);

        final second = await saver.saveFile(
          tempFilePath: tempFile.path,
          displayName: 'my:report?.pdf',
          mimeType: 'application/pdf',
        );
        expect(second.name, 'my_report_ (1).pdf');

        await saver.openFile(second);
        await saver.shareFile(second);
        expect(fakePlatform.openedUris, [second.uri]);
        expect(fakePlatform.sharedUris, [second.uri]);
      },
    );

    test(
      'saveMultipleFiles writes numbered names into the same folder',
      () async {
        final f1 = File('${tempDir.path}/p1.jpg')..writeAsBytesSync([1, 2]);
        final f2 = File('${tempDir.path}/p2.jpg')..writeAsBytesSync([3, 4, 5]);

        final saved = await saver.saveMultipleFiles(
          tempFilePaths: [f1.path, f2.path],
          baseDisplayName: 'scan.pdf',
          extension: 'jpg',
          mimeType: 'image/jpeg',
        );

        expect(saved.map((s) => s.name).toList(), ['scan_1.jpg', 'scan_2.jpg']);
        expect(
          saved.every((s) => s.displayLocation == 'Downloads/Convertly'),
          isTrue,
        );
      },
    );

    test('throws LocalUnreadableFileError when temp file is missing', () async {
      await expectLater(
        () => saver.saveFile(
          tempFilePath: '${tempDir.path}/missing.pdf',
          displayName: 'missing.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(isA<LocalUnreadableFileError>()),
      );
    });

    test('propagates friendly storage errors', () async {
      final tempFile = File('${tempDir.path}/sample.pdf')
        ..writeAsBytesSync([1]);

      fakePlatform.errorToThrow = const StorageFullError();
      await expectLater(
        () => saver.saveFile(
          tempFilePath: tempFile.path,
          displayName: 'sample.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(isA<StorageFullError>()),
      );

      fakePlatform.errorToThrow = const StoragePermissionDeniedError();
      await expectLater(
        () => saver.saveFile(
          tempFilePath: tempFile.path,
          displayName: 'sample.pdf',
          mimeType: 'application/pdf',
        ),
        throwsA(isA<StoragePermissionDeniedError>()),
      );
    });

    test('formats iOS feedback message as Saved in Files > Convertly', () {
      const iosFile = SavedFile(
        displayLocation: 'Files > Convertly',
        uri: '/var/mobile/Documents/Convertly/doc.pdf',
        name: 'doc.pdf',
        sizeBytes: 100,
      );
      expect(iosFile.feedbackMessage, 'Saved in Files > Convertly');
    });
  });
}
