import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';

/// Bundled fallback catalog used only on first launch when neither `/formats`
/// nor a disk cache is available.
abstract final class BundledFormatsSnapshot {
  /// Server-only (Class B) pairs expected from the backend.
  static const List<(String, String, String, bool)> _serverPairs = [
    // Office -> PDF
    ('docx', 'pdf', 'office_libreoffice', false),
    ('pptx', 'pdf', 'office_libreoffice', false),
    ('doc', 'pdf', 'office_libreoffice', false),
    ('ppt', 'pdf', 'office_libreoffice', false),
    ('xls', 'pdf', 'office_libreoffice', false),
    ('xlsx', 'pdf', 'office_libreoffice', false),
    ('odt', 'pdf', 'office_libreoffice', false),
    ('ods', 'pdf', 'office_libreoffice', false),
    ('odp', 'pdf', 'office_libreoffice', false),
    // Old-to-new Office
    ('doc', 'docx', 'office_libreoffice', false),
    ('ppt', 'pptx', 'office_libreoffice', false),
    ('xls', 'xlsx', 'office_libreoffice', false),
    ('xls', 'csv', 'office_libreoffice', false),
    // DOCX conversions
    ('docx', 'odt', 'office_libreoffice', false),
    ('docx', 'rtf', 'office_libreoffice', false),
    ('docx', 'txt', 'office_libreoffice', false),
    ('docx', 'html', 'office_libreoffice', false),
    ('docx', 'epub', 'pandoc_markup', false),
    ('docx', 'md', 'pandoc_markup', false),
    // PDF / PPTX -> DOCX
    ('pdf', 'docx', 'pdf_toolkit', true),
    ('pptx', 'docx', 'office_libreoffice', true),
    // Pandoc & EPUB
    ('txt', 'docx', 'pandoc_markup', false),
    ('md', 'docx', 'pandoc_markup', false),
    ('rtf', 'docx', 'pandoc_markup', false),
    ('html', 'docx', 'pandoc_markup', false),
    ('epub', 'docx', 'pandoc_markup', false),
  ];

  static FormatsCatalog build() {
    final seen = <String>{};
    final pairs = <FormatPair>[];

    for (final localPair in LocalCapabilitiesCatalog.toFormatPairs()) {
      final key = '${localPair.source}->${localPair.target}';
      if (seen.add(key)) {
        pairs.add(localPair);
      }
    }

    if (AppConfig.serverToolsEnabled) {
      for (final (src, dst, converter, bestEffort) in _serverPairs) {
        final key = '$src->$dst';
        if (seen.add(key)) {
          pairs.add(
            FormatPair(
              source: src,
              target: dst,
              converter: converter,
              bestEffort: bestEffort,
            ),
          );
        }
      }
    }

    final bySource = <String, List<String>>{};
    for (final pair in pairs) {
      bySource.putIfAbsent(pair.source, () => <String>[]).add(pair.target);
    }

    return FormatsCatalog(
      totalPairs: pairs.length,
      pairs: List.unmodifiable(pairs),
      bySource: bySource.map(
        (key, value) => MapEntry(key, List.unmodifiable(value)),
      ),
      isSnapshot: true,
    );
  }
}
