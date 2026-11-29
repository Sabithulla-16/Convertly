import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FileFormatUtils.extractExtension', () {
    test('handles standard and uppercase extensions', () {
      expect(FileFormatUtils.extractExtension('report.pdf'), 'pdf');
      expect(FileFormatUtils.extractExtension('PHOTO.PNG'), 'png');
      expect(FileFormatUtils.extractExtension('/tmp/dir/deck.PPTX'), 'pptx');
      expect(FileFormatUtils.extractExtension(r'C:\docs\sheet.xlsx'), 'xlsx');
    });

    test('handles compound extensions like tar.gz', () {
      expect(FileFormatUtils.extractExtension('archive.tar.gz'), 'tar.gz');
      expect(FileFormatUtils.extractExtension('backup.TAR.BZ2'), 'tar.bz2');
    });

    test('handles dotfiles and files without extension', () {
      expect(FileFormatUtils.extractExtension('README'), '');
      expect(FileFormatUtils.extractExtension('.gitignore'), '');
      expect(FileFormatUtils.extractExtension(''), '');
    });
  });

  group('FileFormatUtils.sniffMagicBytes', () {
    test('detects PDF, PNG, JPEG, GIF, WEBP, ZIP, and HEIC', () {
      expect(
        FileFormatUtils.sniffMagicBytes([0x25, 0x50, 0x44, 0x46, 0x2D]),
        'pdf',
      );
      expect(
        FileFormatUtils.sniffMagicBytes([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]),
        'png',
      );
      expect(FileFormatUtils.sniffMagicBytes([0xFF, 0xD8, 0xFF, 0xE0]), 'jpg');
      expect(FileFormatUtils.sniffMagicBytes('GIF89a...'.codeUnits), 'gif');
      expect(FileFormatUtils.sniffMagicBytes('RIFF1234WEBP'.codeUnits), 'webp');
      expect(FileFormatUtils.sniffMagicBytes([0x50, 0x4B, 0x03, 0x04]), 'zip');
      expect(FileFormatUtils.sniffMagicBytes('0000ftypheic'.codeUnits), 'heic');
    });

    test('validates magic compatibility including Office ZIP containers', () {
      expect(
        FileFormatUtils.isMagicCompatible(
          declaredExtension: 'docx',
          sniffedType: 'zip',
        ),
        isTrue,
      );
      expect(
        FileFormatUtils.isMagicCompatible(
          declaredExtension: 'jpeg',
          sniffedType: 'jpg',
        ),
        isTrue,
      );
      expect(
        FileFormatUtils.isMagicCompatible(
          declaredExtension: 'png',
          sniffedType: 'pdf',
        ),
        isFalse,
      );
    });
  });

  group('FileFormatUtils.formatBytes', () {
    test('formats byte units cleanly', () {
      expect(FileFormatUtils.formatBytes(512), '512 B');
      expect(FileFormatUtils.formatBytes(2048), '2.0 KB');
      expect(
        FileFormatUtils.formatBytes(22 * 1024 * 1024 + 400 * 1024),
        '22.4 MB',
      );
    });
  });

  group('FileFormatUtils.truncateMiddle', () {
    test('preserves extension while truncating long filenames', () {
      const longName = 'quarterly_financial_report_2026_final.pdf';
      final truncated = FileFormatUtils.truncateMiddle(longName, maxLength: 24);
      expect(truncated.length, lessThanOrEqualTo(24));
      expect(truncated, endsWith('.pdf'));
      expect(truncated, contains('...'));
    });

    test('leaves short filenames unchanged', () {
      expect(FileFormatUtils.truncateMiddle('short.png'), 'short.png');
    });
  });
}
