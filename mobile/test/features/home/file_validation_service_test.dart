import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/features/home/application/file_validation_service.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FileValidationService', () {
    late FileValidationService validator;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final formatsService = FormatsService(
        repository: FakeFormatsRepository(
          catalog: const FormatsCatalog(
            totalPairs: 3,
            pairs: [
              FormatPair(source: 'pdf', target: 'docx', converter: 'pdf2docx'),
              FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
              FormatPair(
                source: 'pptx',
                target: 'pdf',
                converter: 'libreoffice',
              ),
            ],
            bySource: {
              'pdf': ['docx'],
              'png': ['jpg'],
              'pptx': ['pdf'],
            },
          ),
        ),
        prefs: prefs,
      );
      await formatsService.refresh();
      validator = FileValidationService(formatsService);
    });

    test('detects magic-byte mismatch and applies one-tap extension fix', () {
      final file = PickedFileInfo(
        filename: 'report.png',
        sizeBytes: 4096,
        declaredExtension: 'png',
        headerBytes: const [0x25, 0x50, 0x44, 0x46, 0x2D], // %PDF-
        contentType: 'image/png',
        openStream: () => const Stream.empty(),
      );

      final result = validator.validate(file);
      expect(result, isA<FileMagicMismatch>());
      final mismatch = result as FileMagicMismatch;
      expect(mismatch.sniffedExtension, 'pdf');

      final fixed = validator.applyExtensionFix(
        file,
        mismatch.sniffedExtension,
      );
      expect(fixed.filename, 'report.pdf');
      expect(fixed.declaredExtension, 'pdf');
      expect(
        validator.validate(fixed, ignoreMagicMismatch: true),
        isA<FileValidationSuccess>(),
      );
    });

    test('returns specific message for oversized file', () {
      if (AppConfig.serverToolsEnabled) {
        final file = PickedFileInfo(
          filename: 'deck.pptx',
          sizeBytes: (22.4 * 1024 * 1024).round(),
          declaredExtension: 'pptx',
          headerBytes: const [0x50, 0x4B, 0x03, 0x04],
          contentType:
              'application/vnd.openxmlformats-officedocument.presentationml.presentation',
          openStream: () => const Stream.empty(),
        );

        final result = validator.validate(file);
        expect(result, isA<FileTooLargeError>());
        expect(
          (result as FileTooLargeError).message,
          'PPTX files must be under 15 MB. Yours is 22.4 MB.',
        );
      } else {
        final file = PickedFileInfo(
          filename: 'book.pdf',
          sizeBytes: (55.0 * 1024 * 1024).round(),
          declaredExtension: 'pdf',
          headerBytes: const [0x25, 0x50, 0x44, 0x46],
          contentType: 'application/pdf',
          openStream: () => const Stream.empty(),
        );

        final result = validator.validate(file);
        expect(result, isA<FileTooLargeError>());
        expect(
          (result as FileTooLargeError).message,
          'PDF files must be under 50 MB. Yours is 55.0 MB.',
        );
      }
    });

    test('returns closest supported suggestions for unsupported extension', () {
      final file = PickedFileInfo(
        filename: 'notes.pdd',
        sizeBytes: 1024,
        declaredExtension: 'pdd',
        headerBytes: const [],
        contentType: 'application/octet-stream',
        openStream: () => const Stream.empty(),
      );

      final result = validator.validate(file);
      expect(result, isA<FileUnsupportedError>());
      expect((result as FileUnsupportedError).suggestions, contains('PDF'));
    });

    test('rejects 0-byte file', () {
      final file = PickedFileInfo(
        filename: 'empty.pdf',
        sizeBytes: 0,
        declaredExtension: 'pdf',
        headerBytes: const [],
        contentType: 'application/pdf',
        openStream: () => const Stream.empty(),
      );

      expect(validator.validate(file), isA<FileEmptyError>());
    });
  });
}
