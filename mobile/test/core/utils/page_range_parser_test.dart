import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PageRangeParser', () {
    test('parses single pages and ranges into sorted unique list', () {
      expect(PageRangeParser.parse('1-3, 5, 8-10'), [1, 2, 3, 5, 8, 9, 10]);
      expect(PageRangeParser.parse('5, 1-2, 2'), [1, 2, 5]);
    });

    test('validates against totalPages when provided', () {
      expect(PageRangeParser.parse('1-5', totalPages: 5), [1, 2, 3, 4, 5]);
      expect(
        PageRangeParser.validate('1-6', totalPages: 5),
        'Page 6 exceeds total pages (5).',
      );
    });

    test('rejects empty, backwards, zero, and malformed ranges', () {
      expect(PageRangeParser.validate(''), isNotNull);
      expect(PageRangeParser.validate('5-2'), contains('backwards'));
      expect(PageRangeParser.validate('0-3'), contains('start at 1'));
      expect(PageRangeParser.validate('1-3,'), contains('extra commas'));
      expect(PageRangeParser.validate('abc'), contains('not a valid page'));
    });
  });
}
