import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

enum ToolInputKind { single, multiple }

enum ToolOutputKind { single, multiple, zip }

enum ToolOptionType {
  toggle,
  choice,
  integer,
  pageRange,
  password,
}

@immutable
class ToolOptionChoice {
  const ToolOptionChoice({
    required this.value,
    required this.label,
  });

  final Object value;
  final String label;
}

@immutable
class ToolOptionField {
  const ToolOptionField({
    required this.key,
    required this.label,
    required this.type,
    this.helperText,
    this.defaultValue,
    this.required = false,
    this.choices = const [],
    this.min,
    this.max,
  });

  final String key;
  final String label;
  final ToolOptionType type;
  final String? helperText;
  final Object? defaultValue;
  final bool required;
  final List<ToolOptionChoice> choices;
  final int? min;
  final int? max;
}

/// Typed model for non-pair / multi-file / options-driven tool operations.
@immutable
class ToolOperation {
  const ToolOperation({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.icon,
    required this.inputKind,
    required this.acceptedExtensions,
    required this.sourceFormat,
    required this.targetFormat,
    required this.outputKind,
    this.action,
    this.minFiles = 1,
    this.maxFiles = 1,
    this.optionsSchema = const [],
  });

  final String id;
  final String name;
  final String description;
  final FormatCategory category;
  final IconData icon;
  final ToolInputKind inputKind;
  final List<String> acceptedExtensions;
  final String sourceFormat;
  final String targetFormat;
  final ToolOutputKind outputKind;
  final String? action;
  final int minFiles;
  final int maxFiles;
  final List<ToolOptionField> optionsSchema;
}

/// Registry of backend-backed tool operations filtered by live `/formats`.
abstract final class ToolOperationsCatalog {
  static const List<ToolOperation> all = [
    ToolOperation(
      id: 'merge_pdf',
      name: 'Merge PDF',
      description: 'Combine two or more PDF files in order',
      category: FormatCategory.pdf,
      icon: Symbols.merge,
      inputKind: ToolInputKind.multiple,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'merge',
      minFiles: 2,
      maxFiles: 20,
    ),
    ToolOperation(
      id: 'split_pdf',
      name: 'Split PDF',
      description: 'Split a PDF by page ranges into a ZIP archive',
      category: FormatCategory.pdf,
      icon: Symbols.call_split,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'zip',
      outputKind: ToolOutputKind.zip,
      action: 'split',
      optionsSchema: [
        ToolOptionField(
          key: 'ranges_text',
          label: 'Page ranges (optional)',
          type: ToolOptionType.pageRange,
          helperText:
              'Leave empty to split every page, or enter comma-separated ranges (e.g. 1-3, 4-6).',
        ),
      ],
    ),
    ToolOperation(
      id: 'extract_pdf',
      name: 'Extract Pages',
      description: 'Extract specific pages into a new PDF',
      category: FormatCategory.pdf,
      icon: Symbols.content_cut,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'extract',
      optionsSchema: [
        ToolOptionField(
          key: 'pages',
          label: 'Pages to extract',
          type: ToolOptionType.pageRange,
          required: true,
          helperText: 'Example: 1-3, 5, 8-10',
        ),
      ],
    ),
    ToolOperation(
      id: 'rotate_pdf',
      name: 'Rotate PDF',
      description: 'Rotate all or selected PDF pages',
      category: FormatCategory.pdf,
      icon: Symbols.rotate_right,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'rotate',
      optionsSchema: [
        ToolOptionField(
          key: 'angle',
          label: 'Rotation angle',
          type: ToolOptionType.choice,
          defaultValue: 90,
          required: true,
          choices: [
            ToolOptionChoice(value: 90, label: '90°'),
            ToolOptionChoice(value: 180, label: '180°'),
            ToolOptionChoice(value: 270, label: '270°'),
          ],
        ),
        ToolOptionField(
          key: 'pages',
          label: 'Pages (optional)',
          type: ToolOptionType.pageRange,
          helperText: 'Leave empty to rotate all pages.',
        ),
      ],
    ),
    ToolOperation(
      id: 'compress_pdf',
      name: 'Compress PDF',
      description: 'Reduce PDF file size',
      category: FormatCategory.pdf,
      icon: Symbols.compress,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'compress',
      optionsSchema: [
        ToolOptionField(
          key: 'preset',
          label: 'Compression preset',
          type: ToolOptionType.choice,
          defaultValue: 'ebook',
          choices: [
            ToolOptionChoice(value: 'screen', label: 'Small'),
            ToolOptionChoice(value: 'ebook', label: 'Balanced'),
            ToolOptionChoice(value: 'printer', label: 'High'),
          ],
          helperText: 'Balanced works best for most documents.',
        ),
      ],
    ),
    ToolOperation(
      id: 'protect_pdf',
      name: 'Protect PDF',
      description: 'Add password encryption to a PDF',
      category: FormatCategory.pdf,
      icon: Symbols.lock,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'protect',
      optionsSchema: [
        ToolOptionField(
          key: 'password',
          label: 'Password',
          type: ToolOptionType.password,
          required: true,
          helperText: 'Required to open the protected PDF.',
        ),
      ],
    ),
    ToolOperation(
      id: 'unlock_pdf',
      name: 'Unlock PDF',
      description: 'Remove password protection from a PDF',
      category: FormatCategory.pdf,
      icon: Symbols.lock_open,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      action: 'unlock',
      optionsSchema: [
        ToolOptionField(
          key: 'password',
          label: 'Current password',
          type: ToolOptionType.password,
          required: true,
          helperText: 'Enter the password used to unlock this PDF.',
        ),
      ],
    ),
    ToolOperation(
      id: 'images_to_pdf',
      name: 'Images to PDF',
      description: 'Combine one or more images into a PDF',
      category: FormatCategory.image,
      icon: Symbols.picture_as_pdf,
      inputKind: ToolInputKind.multiple,
      acceptedExtensions: [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'gif',
        'bmp',
        'tiff',
        'heic',
        'heif',
        'avif',
      ],
      sourceFormat: 'png',
      targetFormat: 'pdf',
      outputKind: ToolOutputKind.single,
      maxFiles: 25,
      optionsSchema: [
        ToolOptionField(
          key: 'quality_preset',
          label: 'Quality',
          type: ToolOptionType.choice,
          defaultValue: 'balanced',
          choices: [
            ToolOptionChoice(value: 'original', label: 'Original'),
            ToolOptionChoice(value: 'balanced', label: 'Balanced'),
            ToolOptionChoice(value: 'small', label: 'Small'),
          ],
          helperText: 'Balanced downscales large photos for fast sharing.',
        ),
        ToolOptionField(
          key: 'rotate',
          label: 'Rotate images',
          type: ToolOptionType.choice,
          defaultValue: 0,
          choices: [
            ToolOptionChoice(value: 0, label: '0°'),
            ToolOptionChoice(value: 90, label: '90°'),
            ToolOptionChoice(value: 180, label: '180°'),
            ToolOptionChoice(value: 270, label: '270°'),
          ],
        ),
      ],
    ),
    ToolOperation(
      id: 'pdf_to_jpg',
      name: 'PDF to JPG',
      description: 'Render PDF pages as JPG images',
      category: FormatCategory.pdf,
      icon: Symbols.image,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'jpg',
      outputKind: ToolOutputKind.zip,
      action: 'images',
      optionsSchema: pdfToJpgOptions,
    ),
    ToolOperation(
      id: 'pdf_to_png',
      name: 'PDF to PNG',
      description: 'Render PDF pages as PNG images',
      category: FormatCategory.pdf,
      icon: Symbols.image,
      inputKind: ToolInputKind.single,
      acceptedExtensions: ['pdf'],
      sourceFormat: 'pdf',
      targetFormat: 'png',
      outputKind: ToolOutputKind.zip,
      action: 'images',
      optionsSchema: pdfToPngOptions,
    ),
  ];

  static const List<ToolOptionField> pdfToPngOptions = [
    ToolOptionField(
      key: 'page_mode',
      label: 'Pages',
      type: ToolOptionType.choice,
      defaultValue: 'all',
      choices: [
        ToolOptionChoice(value: 'all', label: 'All pages'),
        ToolOptionChoice(value: 'range', label: 'Page range'),
      ],
    ),
    ToolOptionField(
      key: 'pages',
      label: 'Page range',
      type: ToolOptionType.pageRange,
      required: true,
      helperText: 'Up to 50 pages at once (e.g. 1-3, 5).',
    ),
    ToolOptionField(
      key: 'dpi',
      label: 'Resolution (DPI)',
      type: ToolOptionType.choice,
      defaultValue: 150,
      choices: [
        ToolOptionChoice(value: 72, label: '72 DPI'),
        ToolOptionChoice(value: 150, label: '150 DPI'),
        ToolOptionChoice(value: 300, label: '300 DPI'),
      ],
    ),
  ];

  static const List<ToolOptionField> pdfToJpgOptions = [
    ...pdfToPngOptions,
    ToolOptionField(
      key: 'quality',
      label: 'JPG quality',
      type: ToolOptionType.integer,
      defaultValue: 85,
      min: 1,
      max: 100,
      helperText: '1 to 100 (default 85).',
    ),
  ];

  /// Single-image conversion options exposed by `ImageConverter`.
  static const List<ToolOptionField> imageConversionOptions = [
    ToolOptionField(
      key: 'quality',
      label: 'Quality',
      type: ToolOptionType.integer,
      defaultValue: 85,
      min: 1,
      max: 100,
      helperText: '1 to 100 (applies to JPG, WEBP, AVIF, HEIF).',
    ),
    ToolOptionField(
      key: 'width',
      label: 'Resize width (px)',
      type: ToolOptionType.integer,
      min: 1,
      max: 10000,
      helperText: 'Optional max width in pixels (1–10000).',
    ),
    ToolOptionField(
      key: 'height',
      label: 'Resize height (px)',
      type: ToolOptionType.integer,
      min: 1,
      max: 10000,
      helperText: 'Optional max height in pixels (1–10000).',
    ),
    ToolOptionField(
      key: 'keep_aspect',
      label: 'Keep aspect ratio',
      type: ToolOptionType.toggle,
      defaultValue: true,
      helperText: 'Scale proportionally when resizing.',
    ),
    ToolOptionField(
      key: 'rotate',
      label: 'Rotate',
      type: ToolOptionType.choice,
      defaultValue: 0,
      choices: [
        ToolOptionChoice(value: 0, label: '0°'),
        ToolOptionChoice(value: 90, label: '90°'),
        ToolOptionChoice(value: 180, label: '180°'),
        ToolOptionChoice(value: 270, label: '270°'),
      ],
    ),
    ToolOptionField(
      key: 'strip_metadata',
      label: 'Strip metadata (EXIF)',
      type: ToolOptionType.toggle,
      defaultValue: false,
      helperText: 'Remove camera and location metadata.',
    ),
  ];

  /// Additional options shown only when the target format is ICO.
  static const List<ToolOptionField> icoConversionOptions = [
    ToolOptionField(
      key: 'ico_mode',
      label: 'Non-square framing',
      type: ToolOptionType.choice,
      defaultValue: 'fit_transparent',
      choices: [
        ToolOptionChoice(
          value: 'fit_transparent',
          label: 'Fit with transparent padding',
        ),
        ToolOptionChoice(
          value: 'crop_square',
          label: 'Crop to center square',
        ),
        ToolOptionChoice(
          value: 'fit_color',
          label: 'Fit on a background color',
        ),
      ],
    ),
    ToolOptionField(
      key: 'ico_bg_color',
      label: 'Background color',
      type: ToolOptionType.choice,
      defaultValue: 'white',
      choices: [
        ToolOptionChoice(value: 'white', label: 'White'),
        ToolOptionChoice(value: 'black', label: 'Black'),
        ToolOptionChoice(value: 'emerald', label: 'Emerald'),
        ToolOptionChoice(value: 'forest', label: 'Forest'),
      ],
    ),
  ];

  /// Returns whether [op] is available under the current build configuration.
  static bool isAvailable(ToolOperation op, FormatsService service) {
    if (!AppConfig.serverToolsEnabled) {
      if (op.id == 'compress_pdf') return false;
      return LocalCapabilitiesCatalog.find(
            op.sourceFormat,
            op.targetFormat,
            action: op.action,
          ) !=
          null;
    }
    return service.isSupported(op.sourceFormat, op.targetFormat);
  }

  /// Returns only operations whose `(sourceFormat -> targetFormat)` pair is supported by [service].
  static List<ToolOperation> supportedForCategory(
    FormatCategory category,
    FormatsService service,
  ) {
    return all
        .where((op) => op.category == category && isAvailable(op, service))
        .toList();
  }

  static ToolOperation? byId(String id) {
    for (final op in all) {
      if (op.id == id) return op;
    }
    return null;
  }
}
