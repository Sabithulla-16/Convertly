import 'dart:async';
import 'dart:ui';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/providers/tool_availability_provider.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/utils/page_range_parser.dart';
import 'package:convertly_mobile/core/utils/pdf_metadata_helper.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/features/home/application/file_validation_service.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/widgets/skeleton_box.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/widgets/options_panel.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 02 – Conversion Setup: Select target format and start conversion.
class ConversionSetupScreen extends ConsumerStatefulWidget {
  const ConversionSetupScreen({
    super.key,
    this.initialFile,
    this.preselectedSource,
    this.preselectedTarget,
  });

  final PickedFileInfo? initialFile;
  final String? preselectedSource;
  final String? preselectedTarget;

  @override
  ConsumerState<ConversionSetupScreen> createState() =>
      _ConversionSetupScreenState();
}

class _ConversionSetupScreenState extends ConsumerState<ConversionSetupScreen> {
  PickedFileInfo? _file;
  String? _selectedTarget;
  String? _inlineError;
  bool _isPicking = false;
  bool _isSubmitting = false;
  bool _imageOptionsExpanded = false;
  int? _pdfPageCount;
  final Map<String, dynamic> _imageOptions = {
    'quality': 85,
    'keep_aspect': true,
    'rotate': 0,
    'strip_metadata': false,
    'ico_mode': 'fit_transparent',
    'ico_bg_color': 'white',
    'page_mode': 'all',
    'dpi': 150,
  };

  static const Set<String> _qualityTargets = {
    'jpg',
    'jpeg',
    'webp',
    'avif',
    'heif',
  };

  bool get _showImageOptions =>
      _effectiveSource.isNotEmpty &&
      ref.read(formatsServiceProvider).categoryOf(_effectiveSource) ==
          FormatCategory.image &&
      _selectedTarget != null &&
      _selectedTarget != 'pdf';

  bool get _showPdfToImageOptions =>
      _effectiveSource == 'pdf' &&
      (_selectedTarget == 'jpg' || _selectedTarget == 'png');

  bool get _showAnyOptions => _showImageOptions || _showPdfToImageOptions;

  bool get _isIcoTarget => _selectedTarget?.toLowerCase() == 'ico';

  List<ToolOptionField> _activeImageOptionFields(String? target) {
    if (_showPdfToImageOptions) {
      final base = target?.toLowerCase() == 'jpg'
          ? ToolOperationsCatalog.pdfToJpgOptions
          : ToolOperationsCatalog.pdfToPngOptions;
      final pageMode = _imageOptions['page_mode']?.toString() ?? 'all';
      return base
          .where((f) => f.key != 'pages' || pageMode == 'range')
          .toList();
    }
    final supportsQuality =
        target != null && _qualityTargets.contains(target.toLowerCase());
    final baseFields = ToolOperationsCatalog.imageConversionOptions
        .where((f) => f.key != 'quality' || supportsQuality)
        .toList();
    if (target?.toLowerCase() == 'ico') {
      final mode = _imageOptions['ico_mode']?.toString() ?? 'fit_transparent';
      for (final field in ToolOperationsCatalog.icoConversionOptions) {
        if (field.key == 'ico_bg_color' && mode != 'fit_color') continue;
        baseFields.add(field);
      }
    }
    return baseFields;
  }

  String get _effectiveSource =>
      (_file?.declaredExtension ?? widget.preselectedSource ?? '')
          .toLowerCase();

  @override
  void initState() {
    super.initState();
    _file = widget.initialFile;
    _initTargetSelection();
    if (_file != null) {
      unawaited(_loadPdfMetadata(_file!));
    }
  }

  Future<void> _loadPdfMetadata(PickedFileInfo file) async {
    if (file.declaredExtension.toLowerCase() != 'pdf') {
      if (mounted && _pdfPageCount != null) {
        setState(() => _pdfPageCount = null);
      }
      return;
    }
    try {
      final count = await PdfMetadataHelper.readPageCount(file);
      if (!mounted || _file != file) return;
      setState(() => _pdfPageCount = count);
    } on PdfPasswordError catch (e) {
      if (!mounted || _file != file) return;
      setState(() {
        _pdfPageCount = null;
        _inlineError = '${e.friendlyMessage} ${e.nextAction}';
      });
    }
  }

  void _initTargetSelection() {
    final source = _effectiveSource;
    if (source.isEmpty) return;

    final formatsService = ref.read(formatsServiceProvider);
    final targets = formatsService.targetsFor(source);
    if (targets.isEmpty) return;

    final preselected = widget.preselectedTarget?.toLowerCase();
    if (preselected != null && targets.contains(preselected)) {
      _selectedTarget = preselected;
      return;
    }

    final saved = ref.read(settingsServiceProvider).loadLastTargetFor(source);
    if (saved != null && targets.contains(saved)) {
      _selectedTarget = saved;
      return;
    }

    _selectedTarget = targets.first;
  }

  Future<void> _pickOrChangeFile() async {
    if (_isPicking) return;
    setState(() {
      _isPicking = true;
      _inlineError = null;
    });

    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.light(enabled: haptics));

    final outcome = await ref.read(filePickerServiceProvider).pickAnyFile();
    if (!mounted) return;
    setState(() => _isPicking = false);

    switch (outcome) {
      case FilePickCancelled():
        return;
      case FilePickPermissionDenied(:final sourceName):
        setState(() {
          _inlineError =
              'Permission to access $sourceName was denied. Enable it in device settings.';
        });
      case FilePickFailure(:final message):
        setState(() => _inlineError = message);
      case FilePickSuccess(:final file):
        final validator = FileValidationService(
          ref.read(formatsServiceProvider),
        );
        final result = validator.validate(file, ignoreMagicMismatch: true);
        switch (result) {
          case FileValidationSuccess(:final file):
            setState(() {
              _file = file;
              _pdfPageCount = null;
              _inlineError = null;
              _initTargetSelection();
            });
            unawaited(_loadPdfMetadata(file));
            ref
                .read(conversionControllerProvider.notifier)
                .selectFile(
                  filename: file.filename,
                  sizeBytes: file.sizeBytes,
                  sourceFormat: file.declaredExtension,
                  targetFormat: _selectedTarget,
                );
          case FileEmptyError(:final filename):
            setState(() => _inlineError = '"$filename" is empty (0 bytes).');
          case FileTooLargeError():
            setState(() => _inlineError = result.message);
          case FileUnsupportedError(:final extension):
            setState(
              () => _inlineError =
                  '.${extension.toUpperCase()} files are not supported.',
            );
          case FileMagicMismatch():
            break;
        }
    }
  }

  Future<void> _selectTarget(String target) async {
    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.selection(enabled: haptics));
    setState(() => _selectedTarget = target);
    if (_effectiveSource.isNotEmpty) {
      await ref
          .read(settingsServiceProvider)
          .saveLastTargetFor(_effectiveSource, target);
    }
    if (mounted) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Selected output format ${target.toUpperCase()}',
          Directionality.of(context),
        ),
      );
    }
  }

  Future<void> _startConversion() async {
    final file = _file;
    final target = _selectedTarget;
    if (file == null || target == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.medium(enabled: haptics));

    await ref
        .read(settingsServiceProvider)
        .saveLastTargetFor(_effectiveSource, target);

    final submittedOptions = <String, dynamic>{};
    if (_showPdfToImageOptions) {
      submittedOptions['action'] = 'images';
    }
    if (_showAnyOptions) {
      for (final field in _activeImageOptionFields(target)) {
        final raw = _imageOptions[field.key];
        if (field.type == ToolOptionType.pageRange) {
          final text = raw?.toString() ?? '';
          final err = PageRangeParser.validate(
            text,
            totalPages: _pdfPageCount,
          );
          if (err != null) {
            setState(() {
              _isSubmitting = false;
              _imageOptionsExpanded = true;
              _inlineError = err;
            });
            return;
          }
          submittedOptions[field.key] = text.trim();
        } else if (field.type == ToolOptionType.integer) {
          final parsed = raw is int ? raw : int.tryParse('${raw ?? ''}');
          if (parsed != null) {
            if ((field.min != null && parsed < field.min!) ||
                (field.max != null && parsed > field.max!)) {
              setState(() {
                _isSubmitting = false;
                _inlineError =
                    '${field.label} must be between ${field.min} and ${field.max}.';
              });
              return;
            }
            submittedOptions[field.key] = parsed;
          }
        } else if (raw != null && raw != field.defaultValue) {
          submittedOptions[field.key] = raw;
        }
      }
    }

    final input = ConversionInput(
      filename: file.filename,
      sizeBytes: file.sizeBytes,
      sourceFormat: _effectiveSource,
      targetFormat: target,
      contentType: file.contentType,
      openStream: file.openStream,
      options: submittedOptions,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    unawaited(context.push(AppRoutes.processing, extra: input));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final formatsService = ref.watch(formatsServiceProvider);

    final source = _effectiveSource;
    final targets = source.isNotEmpty
        ? formatsService.targetsFor(source)
        : const <String>[];
    final selectedAvailability = (_selectedTarget != null && source.isNotEmpty)
        ? ref.watch(
            toolAvailabilityProvider(
              ToolAvailabilityQuery(
                sourceFormat: source,
                targetFormat: _selectedTarget!,
              ),
            ),
          )
        : null;
    final isBestEffort =
        _selectedTarget != null &&
        source.isNotEmpty &&
        formatsService.isBestEffort(source, _selectedTarget!);

    final isSelectedLocked = selectedAvailability?.isLocked ?? false;
    final canConvert =
        _file != null &&
        _selectedTarget != null &&
        targets.contains(_selectedTarget) &&
        !isSelectedLocked &&
        !_isSubmitting;

    String? disabledReason;
    if (isSelectedLocked) {
      disabledReason = 'This conversion needs an internet connection.';
    } else if (_file == null) {
      disabledReason = 'Select a file first to start conversion.';
    } else if (targets.isEmpty && formatsState is! FormatsLoading) {
      disabledReason =
          'No compatible output formats found for ${source.toUpperCase()}.';
    } else if (_selectedTarget == null) {
      disabledReason = 'Choose an output format above.';
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: const Text('Convert File'),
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
                // Step 2 of 3 Indicator
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.selectedBackground,
                        borderRadius: AppRadius.fullAll,
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Step 2 of 3',
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Set up your conversion',
                  style: textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Choose the format you want your file converted into.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Selected File Card
                if (_file != null)
                  _SelectedFileCard(
                    file: _file!,
                    categoryIcon: _iconForCategory(
                      formatsService.categoryOf(_file!.declaredExtension),
                    ),
                    isPicking: _isPicking,
                    pageCount: _pdfPageCount,
                    onChangeFile: _pickOrChangeFile,
                  )
                else
                  _MissingFileCard(
                    preselectedSource: source,
                    isPicking: _isPicking,
                    onSelectFile: _pickOrChangeFile,
                  ),

                if (_inlineError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Text(
                      _inlineError!,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.lg),

                // Conversion Format Selection
                Text(
                  'CONVERT TO',
                  style: textTheme.labelSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Source -> Target Visualizer
                        Row(
                          children: [
                            _FormatBadge(
                              label: source.isEmpty
                                  ? 'FILE'
                                  : source.toUpperCase(),
                              highlighted: false,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: colors.selectedBackground,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Symbols.arrow_forward,
                                size: 16,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _FormatBadge(
                              label: _selectedTarget?.toUpperCase() ?? '?',
                              highlighted: _selectedTarget != null,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Available output formats',
                          style: textTheme.labelMedium,
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        if (formatsState is FormatsLoading && targets.isEmpty)
                          const Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              SkeletonBox(width: 72, height: 48),
                              SkeletonBox(width: 72, height: 48),
                              SkeletonBox(width: 72, height: 48),
                            ],
                          )
                        else if (formatsState is FormatsError &&
                            targets.isEmpty)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  formatsState.error.friendlyMessage,
                                  style: textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: () => ref
                                    .read(formatsCatalogProvider.notifier)
                                    .load(forceRefresh: true),
                                child: const Text('Retry'),
                              ),
                            ],
                          )
                        else if (targets.isEmpty)
                          Text(
                            source.isEmpty
                                ? 'Select a file to see available output formats.'
                                : 'No output formats are supported for ${source.toUpperCase()}.',
                            style: textTheme.bodySmall,
                          )
                        else
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: targets.map((target) {
                              final isSelected = target == _selectedTarget;
                              final availability = ref.watch(
                                toolAvailabilityProvider(
                                  ToolAvailabilityQuery(
                                    sourceFormat: source,
                                    targetFormat: target,
                                  ),
                                ),
                              );
                              return _OutputFormatButton(
                                format: target,
                                isSelected: isSelected,
                                availability: availability,
                                onTap: () => _selectTarget(target),
                              );
                            }).toList(),
                          ),

                        if (isBestEffort) ...[
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            decoration: BoxDecoration(
                              color: colors.warningContainer,
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.info,
                                  size: 18,
                                  color: colors.onWarningContainer,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Best-effort conversion: complex layouts may vary slightly.',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.onWarningContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                if (_showAnyOptions) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        InkWell(
                          onTap: () => setState(
                            () =>
                                _imageOptionsExpanded = !_imageOptionsExpanded,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.tune,
                                  size: 20,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Options',
                                    style: textTheme.titleMedium,
                                  ),
                                ),
                                Icon(
                                  _imageOptionsExpanded
                                      ? Symbols.expand_less
                                      : Symbols.expand_more,
                                  color: colors.secondaryText,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_imageOptionsExpanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              0,
                              AppSpacing.md,
                              AppSpacing.md,
                            ),
                            child: OptionsPanel(
                              fields: _activeImageOptionFields(_selectedTarget),
                              values: _imageOptions,
                              totalPages: _pdfPageCount,
                              onChanged: (next) {
                                setState(() {
                                  _imageOptions
                                    ..clear()
                                    ..addAll(next);
                                  _inlineError = null;
                                });
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                if (_isIcoTarget) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Symbols.info,
                            size: 20,
                            color: colors.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'ICO is for icons up to 256 px. PNG is better for photos and screenshots.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.md),

                // Original file unchanged note
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Symbols.info,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Your original file remains unchanged. A new converted file will be generated.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // Primary Convert Button
                FilledButton.icon(
                  onPressed: canConvert ? _startConversion : null,
                  icon: const Icon(Symbols.sync),
                  label: Text(
                    _selectedTarget != null
                        ? 'Convert to ${_selectedTarget!.toUpperCase()}'
                        : 'Select Output Format',
                  ),
                ),

                if (disabledReason != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    disabledReason,
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],

                const SizedBox(height: AppSpacing.md),

                // Security Note
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Symbols.lock,
                      size: 16,
                      color: colors.secondaryText,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        'Secure file processing • Deleted after 24 hours',
                        style: textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconForCategory(FormatCategory category) {
    return switch (category) {
      FormatCategory.pdf => Symbols.picture_as_pdf,
      FormatCategory.image => Symbols.image,
      FormatCategory.office => Symbols.description,
      FormatCategory.data => Symbols.data_object,
      FormatCategory.text => Symbols.article,
      FormatCategory.other => Symbols.insert_drive_file,
    };
  }
}

class _SelectedFileCard extends StatelessWidget {
  const _SelectedFileCard({
    required this.file,
    required this.categoryIcon,
    required this.isPicking,
    required this.onChangeFile,
    this.pageCount,
  });

  final PickedFileInfo file;
  final IconData categoryIcon;
  final bool isPicking;
  final VoidCallback onChangeFile;
  final int? pageCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    final isLargeText = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final changeButton = TextButton(
      onPressed: isPicking ? null : onChangeFile,
      child: const Text('Change file'),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.selectedBackground,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(categoryIcon, color: colors.primary, size: 24),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        FileFormatUtils.truncateMiddle(file.filename),
                        style: AppTypography.mono(
                          color: colors.primaryText,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        pageCount != null
                            ? '${file.declaredExtension.toUpperCase()} • ${FileFormatUtils.formatBytes(file.sizeBytes)} • $pageCount pages'
                            : '${file.declaredExtension.toUpperCase()} • ${FileFormatUtils.formatBytes(file.sizeBytes)}',
                        style: AppTypography.mono(
                          color: colors.secondaryText,
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Symbols.check_circle,
                            size: 14,
                            color: colors.primary,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              'Ready to convert',
                              style: textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isLargeText) ...[
                  const SizedBox(width: AppSpacing.sm),
                  changeButton,
                ],
              ],
            ),
            if (isLargeText) ...[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: changeButton,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MissingFileCard extends StatelessWidget {
  const _MissingFileCard({
    required this.preselectedSource,
    required this.isPicking,
    required this.onSelectFile,
  });

  final String preselectedSource;
  final bool isPicking;
  final VoidCallback onSelectFile;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final sourceLabel = preselectedSource.isEmpty
        ? 'a file'
        : 'a ${preselectedSource.toUpperCase()} file';

    return Card(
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
              child: Icon(Symbols.upload_file, color: colors.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No file selected', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Choose $sourceLabel to continue.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: isPicking ? null : onSelectFile,
              style: FilledButton.styleFrom(
                minimumSize: const Size(88, AppSpacing.minTouchTarget),
              ),
              child: const Text('Select'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatBadge extends StatelessWidget {
  const _FormatBadge({
    required this.label,
    required this.highlighted,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: highlighted ? colors.selectedBackground : colors.background,
        borderRadius: AppRadius.smAll,
        border: Border.all(
          color: highlighted ? colors.primary : colors.border,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.mono(
          color: highlighted ? colors.primary : colors.primaryText,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _OutputFormatButton extends StatelessWidget {
  const _OutputFormatButton({
    required this.format,
    required this.isSelected,
    required this.availability,
    required this.onTap,
  });

  final String format;
  final bool isSelected;
  final ToolAvailability availability;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final isLocked = availability.isLocked;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final inner = AnimatedOpacity(
      duration: duration,
      opacity: isLocked ? 0.55 : 1.0,
      child: ImageFiltered(
        enabled: isLocked,
        imageFilter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isSelected && !isLocked) ...[
              Icon(
                Symbols.check,
                size: 16,
                color: colors.onPrimary,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              format.toUpperCase(),
              style: AppTypography.mono(
                color: isSelected && !isLocked
                    ? colors.onPrimary
                    : colors.primaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    final button = InkWell(
      onTap: isLocked
          ? () => unawaited(showNeedsInternetSheet(context))
          : onTap,
      borderRadius: AppRadius.mdAll,
      child: Container(
        constraints: const BoxConstraints(
          minWidth: 76,
          minHeight: AppSpacing.minTouchTarget,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: isSelected && !isLocked
              ? colors.primary
              : colors.cardBackground,
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: isSelected && !isLocked ? colors.primary : colors.border,
            width: isSelected && !isLocked ? 1.5 : 1,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRect(child: inner),
            if (isLocked)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.cardBackground,
                  borderRadius: AppRadius.fullAll,
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.cloud_off,
                      size: 12,
                      color: colors.primaryText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Needs internet',
                      style: textTheme.labelSmall?.copyWith(
                        color: colors.primaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    if (isLocked) {
      return Semantics(
        container: true,
        enabled: false,
        label: '${format.toUpperCase()}, needs internet, unavailable',
        excludeSemantics: true,
        child: button,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Output format ${format.toUpperCase()}',
      child: button,
    );
  }
}
