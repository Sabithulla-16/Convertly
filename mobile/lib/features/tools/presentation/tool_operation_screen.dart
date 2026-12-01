import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:convertly_mobile/core/utils/pdf_metadata_helper.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/multi_file_picker.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/options_panel.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/page_range_field.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

enum _SplitMode { everyPage, pageRanges }

enum _RotateScope { allPages, specificPages }

/// Reusable screen for multi-file and options-driven [ToolOperation]s.
class ToolOperationScreen extends ConsumerStatefulWidget {
  const ToolOperationScreen({
    required this.operationId,
    this.initialFiles = const [],
    super.key,
  });

  final String operationId;
  final List<PickedFileInfo> initialFiles;

  @override
  ConsumerState<ToolOperationScreen> createState() =>
      _ToolOperationScreenState();
}

class _ToolOperationScreenState extends ConsumerState<ToolOperationScreen> {
  final List<PickedFileInfo> _files = [];
  final Map<String, dynamic> _optionValues = {};
  final Map<String, String?> _optionErrors = {};

  bool _isPicking = false;
  String? _fileError;
  int? _pdfPageCount;

  // Split PDF state
  _SplitMode _splitMode = _SplitMode.everyPage;
  String _splitRangesText = '';
  String? _splitRangesError;

  // Rotate PDF state
  int _rotateAngle = 90;
  _RotateScope _rotateScope = _RotateScope.allPages;
  String _rotatePagesText = '';
  String? _rotatePagesError;

  ToolOperation? get _operation =>
      ToolOperationsCatalog.byId(widget.operationId);

  @override
  void initState() {
    super.initState();
    _files.addAll(widget.initialFiles);
    final op = _operation;
    if (op != null) {
      for (final field in op.optionsSchema) {
        if (field.defaultValue != null) {
          _optionValues[field.key] = field.defaultValue;
        }
      }
    }
    if (_files.isNotEmpty) {
      unawaited(_loadPdfPageCount(_files.first));
    }
  }

  Future<void> _loadPdfPageCount(PickedFileInfo file) async {
    if (file.declaredExtension.toLowerCase() != 'pdf') {
      if (mounted && _pdfPageCount != null) {
        setState(() => _pdfPageCount = null);
      }
      return;
    }
    try {
      final count = await PdfMetadataHelper.readPageCount(file);
      if (!mounted || _files.isEmpty || _files.first != file) return;
      setState(() => _pdfPageCount = count);
    } on PdfPasswordError catch (e) {
      if (!mounted) return;
      setState(() {
        _pdfPageCount = null;
        _fileError = '${e.friendlyMessage} ${e.nextAction}';
      });
    }
  }

  List<ToolOptionField> _visibleOptionFields(ToolOperation op) {
    final pageMode = _optionValues['page_mode']?.toString();
    if (pageMode == null) return op.optionsSchema;
    return op.optionsSchema
        .where((f) => f.key != 'pages' || pageMode == 'range')
        .toList();
  }

  Future<void> _pickFiles(ToolOperation op) async {
    if (_isPicking) return;
    setState(() {
      _isPicking = true;
      _fileError = null;
    });

    final picker = ref.read(filePickerServiceProvider);
    final formatsService = ref.read(formatsServiceProvider);

    try {
      final outcome = await picker.pickMultipleFiles(
        allowedExtensions: op.acceptedExtensions,
      );
      if (!mounted) return;

      switch (outcome) {
        case MultiFilePickCancelled():
          break;
        case MultiFilePickPermissionDenied(:final sourceName):
          setState(() {
            _fileError =
                'Permission to access $sourceName was denied. Allow access in settings and try again.';
          });
        case MultiFilePickFailure(:final message):
          setState(() => _fileError = message);
        case MultiFilePickSuccess(:final files):
          _addPickedFiles(op, files, formatsService);
      }
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  void _addPickedFiles(
    ToolOperation op,
    List<PickedFileInfo> picked,
    FormatsService formatsService,
  ) {
    final errors = <String>[];
    final accepted = <PickedFileInfo>[];

    for (final file in picked) {
      if (file.sizeBytes <= 0) {
        errors.add('"${file.filename}" is empty (0 bytes).');
        continue;
      }

      final ext = file.declaredExtension.toLowerCase();
      if (!op.acceptedExtensions.contains(ext)) {
        errors.add(
          '"${file.filename}" is not a supported ${op.acceptedExtensions.join('/').toUpperCase()} file.',
        );
        continue;
      }

      final sniffed = FileFormatUtils.sniffMagicBytes(file.headerBytes);
      if (sniffed != null &&
          !FileFormatUtils.isMagicCompatible(
            declaredExtension: ext,
            sniffedType: sniffed,
          )) {
        errors.add(
          '"${file.filename}" appears to be ${sniffed.toUpperCase()}, not ${ext.toUpperCase()}.',
        );
        continue;
      }

      final maxBytes = formatsService.limitsFor(ext);
      if (file.sizeBytes > maxBytes) {
        final maxMb = (maxBytes / (1024 * 1024)).round();
        final actualMb = (file.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
        errors.add(
          '"${file.filename}" ($actualMb MB) exceeds the $maxMb MB per-file limit.',
        );
        continue;
      }

      accepted.add(file);
    }

    setState(() {
      if (op.inputKind == ToolInputKind.single) {
        if (accepted.isNotEmpty) {
          _files
            ..clear()
            ..add(accepted.first);
        }
      } else {
        for (final file in accepted) {
          if (_files.length >= op.maxFiles) {
            errors.add('You can select up to ${op.maxFiles} files.');
            break;
          }
          _files.add(file);
        }
      }
      _fileError = errors.isEmpty ? null : errors.first;
    });
    if (op.inputKind == ToolInputKind.single && accepted.isNotEmpty) {
      unawaited(_loadPdfPageCount(accepted.first));
    }
  }

  void _reorderFiles(int oldIndex, int newIndex) {
    setState(() {
      var targetIndex = newIndex;
      if (targetIndex > oldIndex) targetIndex -= 1;
      final item = _files.removeAt(oldIndex);
      _files.insert(targetIndex, item);
    });
  }

  void _removeFile(int index) {
    setState(() {
      _files.removeAt(index);
      _fileError = null;
    });
  }

  bool _validateAndBuildOptions(
    ToolOperation op,
    FormatsService formatsService,
    Map<String, dynamic> outOptions,
  ) {
    var valid = true;
    String? nextFileError;

    if (_files.length < op.minFiles) {
      nextFileError = op.minFiles == 1
          ? 'Please select a ${op.acceptedExtensions.first.toUpperCase()} file.'
          : 'Please select at least ${op.minFiles} files.';
      valid = false;
    } else if (_files.length > op.maxFiles) {
      nextFileError = 'Please select at most ${op.maxFiles} files.';
      valid = false;
    } else if (op.inputKind == ToolInputKind.multiple) {
      final totalBytes = _files.fold<int>(0, (s, f) => s + f.sizeBytes);
      final maxTotalBytes = formatsService.overallMaxFileSizeMb * 1024 * 1024;
      if (totalBytes > maxTotalBytes) {
        nextFileError =
            'Total size exceeds the ${formatsService.overallMaxFileSizeMb} MB limit. Remove a file and try again.';
        valid = false;
      }
    }

    if (op.action != null) {
      outOptions['action'] = op.action;
    }

    String? splitErr;
    String? rotateErr;
    final nextOptionErrors = <String, String?>{};

    if (op.id == 'split_pdf') {
      if (_splitMode == _SplitMode.pageRanges) {
        splitErr = PageRangeParser.validate(_splitRangesText);
        if (splitErr != null) {
          valid = false;
        } else {
          final ranges = _splitRangesText
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          outOptions['ranges'] = ranges;
        }
      }
    } else if (op.id == 'rotate_pdf') {
      outOptions['angle'] = _rotateAngle;
      if (_rotateScope == _RotateScope.specificPages) {
        rotateErr = PageRangeParser.validate(_rotatePagesText);
        if (rotateErr != null) {
          valid = false;
        } else {
          outOptions['pages'] = _rotatePagesText.trim();
        }
      }
    } else {
      for (final field in _visibleOptionFields(op)) {
        final value = _optionValues[field.key];
        if (field.type == ToolOptionType.pageRange) {
          final text = (value as String?) ?? '';
          if (field.required || text.trim().isNotEmpty) {
            final err = PageRangeParser.validate(
              text,
              totalPages: _pdfPageCount,
            );
            if (err != null) {
              nextOptionErrors[field.key] = err;
              valid = false;
            } else if (text.trim().isNotEmpty) {
              outOptions[field.key] = text.trim();
            }
          }
        } else if (field.type == ToolOptionType.password) {
          final text = (value as String?) ?? '';
          if (field.required && text.isEmpty) {
            nextOptionErrors[field.key] = '${field.label} is required.';
            valid = false;
          } else if (text.isNotEmpty) {
            outOptions[field.key] = text;
          }
        } else if (field.type == ToolOptionType.integer) {
          final intVal = value is int ? value : int.tryParse('${value ?? ''}');
          if (field.required && intVal == null) {
            nextOptionErrors[field.key] = '${field.label} is required.';
            valid = false;
          } else if (intVal != null) {
            if (field.min != null && intVal < field.min!) {
              nextOptionErrors[field.key] = 'Minimum is ${field.min}.';
              valid = false;
            } else if (field.max != null && intVal > field.max!) {
              nextOptionErrors[field.key] = 'Maximum is ${field.max}.';
              valid = false;
            } else {
              outOptions[field.key] = intVal;
            }
          }
        } else if (value != null) {
          outOptions[field.key] = value;
        }
      }
    }

    setState(() {
      _fileError = nextFileError;
      _splitRangesError = splitErr;
      _rotatePagesError = rotateErr;
      _optionErrors
        ..clear()
        ..addAll(nextOptionErrors);
    });

    return valid;
  }

  void _submit(ToolOperation op) {
    final formatsService = ref.read(formatsServiceProvider);
    final options = <String, dynamic>{};
    if (!_validateAndBuildOptions(op, formatsService, options)) {
      return;
    }

    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.selection(enabled: haptics));

    if (op.id == 'pdf_to_jpg' || op.id == 'pdf_to_png') {
      options['image_format'] = op.targetFormat;
    }

    final inputs = _files
        .map(
          (f) => ConversionInput(
            filename: f.filename,
            sizeBytes: f.sizeBytes,
            sourceFormat: op.id == 'images_to_pdf'
                ? f.declaredExtension.toLowerCase()
                : op.sourceFormat,
            targetFormat: op.targetFormat,
            contentType: f.contentType,
            openStream: f.openStream,
          ),
        )
        .toList();

    final multiInput = MultiFileConversionInput(
      inputs: inputs,
      extraOptions: options,
      displayFilename: op.id == 'merge_pdf' ? 'merged.pdf' : null,
    );

    if (op.id == 'protect_pdf' || op.id == 'unlock_pdf') {
      setState(() => _optionValues.remove('password'));
    }

    unawaited(context.push(AppRoutes.processing, extra: multiInput));
  }

  @override
  Widget build(BuildContext context) {
    final op = _operation;
    if (op == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tool')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Tool not found.',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.tools),
                  child: const Text('Back to Tools'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsService = ref.watch(formatsServiceProvider);
    final isSupported = formatsService.isSupported(
      op.sourceFormat,
      op.targetFormat,
    );
    final perFileLimitMb =
        (formatsService.limitsFor(op.sourceFormat) / (1024 * 1024)).round();
    final overallLimitMb = formatsService.overallMaxFileSizeMb;
    final overallLimitBytes = overallLimitMb * 1024 * 1024;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text(op.name),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                // Operation header card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.selectedBackground,
                            borderRadius: AppRadius.mdAll,
                          ),
                          child: Icon(
                            op.icon,
                            color: colors.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(op.name, style: textTheme.headlineSmall),
                              const SizedBox(height: AppSpacing.xs),
                              Text(op.description, style: textTheme.bodySmall),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                op.inputKind == ToolInputKind.multiple
                                    ? (op.id == 'images_to_pdf'
                                          ? '${op.minFiles}–${op.maxFiles} files • Max $overallLimitMb MB total'
                                          : '${op.minFiles}–${op.maxFiles} files • Max $overallLimitMb MB total • Max 200 pages')
                                    : 'Max $perFileLimitMb MB • Max 200 pages',
                                style: textTheme.labelSmall?.copyWith(
                                  color: colors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                if (!isSupported)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Row(
                        children: [
                          Icon(Symbols.info, color: colors.secondaryText),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              'This operation is currently unavailable on the server.',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  if (op.inputKind == ToolInputKind.multiple) ...[
                    Text('Files', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.sm),
                    MultiFilePicker(
                      files: _files,
                      maxTotalBytes: overallLimitBytes,
                      maxFiles: op.maxFiles,
                      addLabel: op.id == 'images_to_pdf'
                          ? (_files.isEmpty ? 'Select images' : 'Add images')
                          : (_files.isEmpty ? 'Select PDFs' : 'Add PDFs'),
                      isPicking: _isPicking,
                      onAddFiles: () => _pickFiles(op),
                      onReorder: _reorderFiles,
                      onRemoveAt: _removeFile,
                    ),
                    if (op.id == 'merge_pdf') ...[
                      const SizedBox(height: AppSpacing.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            children: [
                              Icon(
                                Symbols.output,
                                size: 20,
                                color: colors.secondaryText,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                'Output file:',
                                style: textTheme.bodySmall,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                'merged.pdf',
                                style: AppTypography.mono(
                                  color: colors.primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ] else ...[
                    Text('Input File', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.sm),
                    _SingleFileCard(
                      file: _files.isEmpty ? null : _files.first,
                      isPicking: _isPicking,
                      onPick: () => _pickFiles(op),
                    ),
                  ],

                  if (_fileError != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    _InlineErrorBanner(message: _fileError!),
                  ],

                  const SizedBox(height: AppSpacing.lg),

                  if (op.id == 'split_pdf')
                    _buildSplitOptions(colors, textTheme)
                  else if (op.id == 'rotate_pdf')
                    _buildRotateOptions(colors, textTheme)
                  else if (op.optionsSchema.isNotEmpty) ...[
                    OptionsPanel(
                      fields: _visibleOptionFields(op),
                      values: _optionValues,
                      totalPages: _pdfPageCount,
                      onChanged: (next) {
                        setState(() {
                          _optionValues
                            ..clear()
                            ..addAll(next);
                          _optionErrors.clear();
                        });
                      },
                    ),
                    if (_optionErrors.values
                        .whereType<String>()
                        .isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _InlineErrorBanner(
                        message: _optionErrors.values.whereType<String>().first,
                      ),
                    ],
                  ],

                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isPicking ? null : () => _submit(op),
                      icon: Icon(op.icon),
                      label: Text(op.name),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSplitOptions(AppColors colors, TextTheme textTheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Split mode', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                ChoiceChip(
                  label: const Text('Split every page'),
                  selected: _splitMode == _SplitMode.everyPage,
                  onSelected: (_) {
                    setState(() {
                      _splitMode = _SplitMode.everyPage;
                      _splitRangesError = null;
                    });
                  },
                ),
                ChoiceChip(
                  label: const Text('Page ranges'),
                  selected: _splitMode == _SplitMode.pageRanges,
                  onSelected: (_) {
                    setState(() => _splitMode = _SplitMode.pageRanges);
                  },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _splitMode == _SplitMode.everyPage
                  ? 'Every page will be saved as a separate PDF inside a ZIP archive.'
                  : 'Each comma-separated range becomes a separate PDF inside a ZIP archive.',
              style: textTheme.bodySmall?.copyWith(color: colors.secondaryText),
            ),
            if (_splitMode == _SplitMode.pageRanges) ...[
              const SizedBox(height: AppSpacing.md),
              PageRangeField(
                label: 'Page ranges',
                initialValue: _splitRangesText,
                helperText: 'Example: 1-3, 4-6, 7',
                required: true,
                onChanged: (val) {
                  _splitRangesText = val;
                  if (_splitRangesError != null) {
                    setState(() => _splitRangesError = null);
                  }
                },
              ),
              if (_splitRangesError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _InlineErrorBanner(message: _splitRangesError!),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRotateOptions(AppColors colors, TextTheme textTheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Rotation angle', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final angle in const [90, 180, 270])
                  ChoiceChip(
                    label: Text('$angle°'),
                    selected: _rotateAngle == angle,
                    onSelected: (_) => setState(() => _rotateAngle = angle),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Pages to rotate', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                ChoiceChip(
                  label: const Text('All pages'),
                  selected: _rotateScope == _RotateScope.allPages,
                  onSelected: (_) {
                    setState(() {
                      _rotateScope = _RotateScope.allPages;
                      _rotatePagesError = null;
                    });
                  },
                ),
                ChoiceChip(
                  label: const Text('Specific pages'),
                  selected: _rotateScope == _RotateScope.specificPages,
                  onSelected: (_) {
                    setState(() => _rotateScope = _RotateScope.specificPages);
                  },
                ),
              ],
            ),
            if (_rotateScope == _RotateScope.specificPages) ...[
              const SizedBox(height: AppSpacing.md),
              PageRangeField(
                label: 'Page ranges',
                initialValue: _rotatePagesText,
                helperText: 'Example: 1-3, 5, 8-10',
                required: true,
                onChanged: (val) {
                  _rotatePagesText = val;
                  if (_rotatePagesError != null) {
                    setState(() => _rotatePagesError = null);
                  }
                },
              ),
              if (_rotatePagesError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _InlineErrorBanner(message: _rotatePagesError!),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SingleFileCard extends StatelessWidget {
  const _SingleFileCard({
    required this.file,
    required this.isPicking,
    required this.onPick,
  });

  final PickedFileInfo? file;
  final bool isPicking;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    if (file == null) {
      return Card(
        child: InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: isPicking ? null : onPick,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                Icon(Symbols.upload_file, size: 36, color: colors.primary),
                const SizedBox(height: AppSpacing.sm),
                Text('Select a PDF file', style: textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Tap to choose a PDF from your device',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.selectedBackground,
                borderRadius: AppRadius.mdAll,
              ),
              child: Icon(Symbols.picture_as_pdf, color: colors.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file!.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      color: colors.primaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    FileFormatUtils.formatBytes(file!.sizeBytes),
                    style: AppTypography.mono(
                      color: colors.secondaryText,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
              ),
              onPressed: isPicking ? null : onPick,
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Icon(Symbols.error, color: colors.error, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: colors.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
