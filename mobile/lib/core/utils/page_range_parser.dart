/// Validates and parses 1-based page range strings like `"1-3, 5, 8-10"`.
abstract final class PageRangeParser {
  /// Validates [input] and returns sorted, deduplicated 1-based page numbers,
  /// or throws a [FormatException] with a user-friendly message.
  ///
  /// When [totalPages] is known, also enforces `1 <= page <= totalPages`.
  static List<int> parse(String input, {int? totalPages}) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(
        'Enter at least one page or range (e.g. 1-3, 5).',
      );
    }

    final pages = <int>{};
    final tokens = trimmed.split(',');
    for (final rawToken in tokens) {
      final token = rawToken.trim();
      if (token.isEmpty) {
        throw const FormatException('Remove extra commas in the page range.');
      }
      if (token.contains('-')) {
        final parts = token.split('-');
        if (parts.length != 2 ||
            parts[0].trim().isEmpty ||
            parts[1].trim().isEmpty) {
          throw FormatException(
            "Invalid range '$token'. Use start-end (e.g. 1-3).",
          );
        }
        final start = int.tryParse(parts[0].trim());
        final end = int.tryParse(parts[1].trim());
        if (start == null || end == null) {
          throw FormatException("Invalid numbers in range '$token'.");
        }
        if (start < 1) {
          throw const FormatException(
            'Page numbers must start at 1 or higher.',
          );
        }
        if (end < start) {
          throw FormatException(
            "Range '$token' is backwards ($start must be <= $end).",
          );
        }
        if (totalPages != null && end > totalPages) {
          throw FormatException('Page $end exceeds total pages ($totalPages).');
        }
        for (var p = start; p <= end; p++) {
          pages.add(p);
        }
      } else {
        final page = int.tryParse(token);
        if (page == null) {
          throw FormatException("'$token' is not a valid page number.");
        }
        if (page < 1) {
          throw const FormatException(
            'Page numbers must start at 1 or higher.',
          );
        }
        if (totalPages != null && page > totalPages) {
          throw FormatException(
            'Page $page exceeds total pages ($totalPages).',
          );
        }
        pages.add(page);
      }
    }

    final sorted = pages.toList()..sort();
    return sorted;
  }

  /// Returns an error string if invalid, or `null` if valid.
  static String? validate(String input, {int? totalPages}) {
    try {
      parse(input, totalPages: totalPages);
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }
}
