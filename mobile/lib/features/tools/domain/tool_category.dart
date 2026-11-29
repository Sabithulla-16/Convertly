import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Metadata for each of the 5 conversion categories shared by Tools (05) and Category Detail (07).
@immutable
class ToolCategoryInfo {
  const ToolCategoryInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.category,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final FormatCategory category;

  static const List<ToolCategoryInfo> all = [
    ToolCategoryInfo(
      id: 'pdf',
      title: 'PDF Tools',
      description: 'Convert and manage PDF documents',
      icon: Symbols.picture_as_pdf,
      category: FormatCategory.pdf,
    ),
    ToolCategoryInfo(
      id: 'image',
      title: 'Image Converter',
      description: 'Convert image formats',
      icon: Symbols.image,
      category: FormatCategory.image,
    ),
    ToolCategoryInfo(
      id: 'office',
      title: 'Office Converter',
      description: 'Convert Office documents',
      icon: Symbols.description,
      category: FormatCategory.office,
    ),
    ToolCategoryInfo(
      id: 'data',
      title: 'Data Converter',
      description: 'Convert structured data',
      icon: Symbols.data_object,
      category: FormatCategory.data,
    ),
    ToolCategoryInfo(
      id: 'text',
      title: 'Text & Document',
      description: 'Convert text and publishing formats',
      icon: Symbols.article,
      category: FormatCategory.text,
    ),
  ];

  static ToolCategoryInfo? byId(String id) {
    final normalized = id.trim().toLowerCase();
    for (final item in all) {
      if (item.id == normalized) return item;
    }
    return null;
  }
}
