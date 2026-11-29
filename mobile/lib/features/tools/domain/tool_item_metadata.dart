import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Typed metadata for an individual conversion tool inside Category Detail (07).
@immutable
class ToolItemMetadata {
  const ToolItemMetadata({
    required this.id,
    required this.name,
    required this.description,
    required this.source,
    required this.target,
    required this.category,
    required this.icon,
    this.isPopular = false,
  });

  final String id;
  final String name;
  final String description;
  final String source;
  final String target;
  final FormatCategory category;
  final IconData icon;
  final bool isPopular;
}

/// Builds category tool lists from live `/formats` data + typed local metadata.
abstract final class ToolMetadataCatalog {
  static final Map<
    String,
    ({String name, String description, IconData icon, bool popular})
  >
  _overrides = {
    'pdf->docx': (
      name: 'PDF to DOCX',
      description: 'Convert PDF into editable Word format',
      icon: Symbols.description,
      popular: true,
    ),
    'pdf->jpg': (
      name: 'PDF to JPG',
      description: 'Convert PDF pages into JPG images',
      icon: Symbols.image,
      popular: true,
    ),
    'pdf->txt': (
      name: 'PDF to TXT',
      description: 'Extract plain text from PDF pages',
      icon: Symbols.article,
      popular: true,
    ),
    'pdf->zip': (
      name: 'PDF to ZIP',
      description: 'Export PDF pages as packaged files',
      icon: Symbols.folder_zip,
      popular: true,
    ),
    'png->jpg': (
      name: 'PNG to JPG',
      description: 'Compress PNG images to JPG format',
      icon: Symbols.image,
      popular: true,
    ),
    'jpg->png': (
      name: 'JPG to PNG',
      description: 'Convert JPG photos to lossless PNG',
      icon: Symbols.image,
      popular: true,
    ),
    'jpg->webp': (
      name: 'JPG to WEBP',
      description: 'Optimize JPG images for the web',
      icon: Symbols.image,
      popular: true,
    ),
    'png->webp': (
      name: 'PNG to WEBP',
      description: 'Reduce PNG size with WEBP encoding',
      icon: Symbols.image,
      popular: true,
    ),
    'docx->pdf': (
      name: 'DOCX to PDF',
      description: 'Convert Word documents to PDF',
      icon: Symbols.picture_as_pdf,
      popular: true,
    ),
    'xlsx->csv': (
      name: 'XLSX to CSV',
      description: 'Export Excel spreadsheets to CSV',
      icon: Symbols.table_chart,
      popular: true,
    ),
    'csv->xlsx': (
      name: 'CSV to XLSX',
      description: 'Convert CSV data into Excel workbooks',
      icon: Symbols.table_chart,
      popular: true,
    ),
    'pptx->docx': (
      name: 'PPTX to DOCX',
      description: 'Extract presentation content to Word',
      icon: Symbols.description,
      popular: true,
    ),
    'json->csv': (
      name: 'JSON to CSV',
      description: 'Flatten JSON arrays into CSV rows',
      icon: Symbols.data_object,
      popular: true,
    ),
    'csv->json': (
      name: 'CSV to JSON',
      description: 'Transform CSV tables into JSON',
      icon: Symbols.data_object,
      popular: true,
    ),
    'xml->json': (
      name: 'XML to JSON',
      description: 'Convert XML documents to JSON',
      icon: Symbols.data_object,
      popular: true,
    ),
    'json->xml': (
      name: 'JSON to XML',
      description: 'Convert JSON objects into XML',
      icon: Symbols.data_object,
      popular: false,
    ),
    'yaml->json': (
      name: 'YAML to JSON',
      description: 'Convert YAML configs into JSON',
      icon: Symbols.data_object,
      popular: false,
    ),
  };

  /// Returns all backend-supported pair conversions belonging to [category].
  ///
  /// Excludes self-pairs (`source == target`, e.g. `pdf -> pdf`) and anything
  /// not present in [catalog].
  static List<ToolItemMetadata> itemsForCategory({
    required FormatCategory category,
    required FormatsCatalog catalog,
    required FormatsService service,
  }) {
    final items = <ToolItemMetadata>[];
    final seen = <String>{};

    for (final pair in catalog.pairs) {
      if (pair.source == pair.target) continue;
      if (service.categoryOf(pair.source) != category) continue;

      final key = '${pair.source}->${pair.target}';
      if (!seen.add(key)) continue;

      final meta = _overrides[key];
      final srcUpper = pair.source.toUpperCase();
      final dstUpper = pair.target.toUpperCase();

      items.add(
        ToolItemMetadata(
          id: key,
          name: meta?.name ?? '$srcUpper to $dstUpper',
          description:
              meta?.description ??
              'Convert $srcUpper files to $dstUpper format',
          source: pair.source,
          target: pair.target,
          category: category,
          icon: meta?.icon ?? _defaultIconFor(category),
          isPopular: meta?.popular ?? false,
        ),
      );
    }

    items.sort((a, b) {
      if (a.isPopular != b.isPopular) {
        return a.isPopular ? -1 : 1;
      }
      return a.name.compareTo(b.name);
    });

    return items;
  }

  static IconData _defaultIconFor(FormatCategory category) {
    return switch (category) {
      FormatCategory.pdf => Symbols.picture_as_pdf,
      FormatCategory.image => Symbols.image,
      FormatCategory.office => Symbols.description,
      FormatCategory.data => Symbols.data_object,
      FormatCategory.text => Symbols.article,
      FormatCategory.other => Symbols.swap_horiz,
    };
  }
}
