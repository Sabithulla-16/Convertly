import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 4 – Save & Export: Configure name, format, quality, PDF page size,
/// and export via the shared [FileSaver].
class ScannerExportScreen extends ConsumerStatefulWidget {
  const ScannerExportScreen({super.key});

  @override
  ConsumerState<ScannerExportScreen> createState() =>
      _ScannerExportScreenState();
}

class _ScannerExportScreenState extends ConsumerState<ScannerExportScreen> {
  static const Duration _estimateDebounceDelay = Duration(milliseconds: 250);
  static const Duration _progressMinInterval = Duration(milliseconds: 200);

  late final TextEditingController _nameController;
  final ValueNotifier<int?> _estimatedBytesNotifier = ValueNotifier<int?>(null);
  final ValueNotifier<ScanExportInProgress?> _progressNotifier =
      ValueNotifier<ScanExportInProgress?>(null);

  Timer? _estimateDebounce;
  int _estimateGeneration = 0;
  DateTime? _lastProgressEmit;

  ScanExportFormat _format = ScanExportFormat.pdf;
  ScanExportFormat _imageFormat = ScanExportFormat.jpg;
  ScanQualityPreset _quality = ScanQualityPreset.balanced;
  PdfPageSize _pageSize = PdfPageSize.auto;
  bool _pdfOptionsExpanded = false;
  bool _isExporting = false;
  ScanExportFailure? _failure;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: ExportOptions.defaultNameForDate(DateTime.now()),
    );
    _scheduleEstimate();
  }

  @override
  void dispose() {
    _estimateDebounce?.cancel();
    _nameController.dispose();
    _estimatedBytesNotifier.dispose();
    _progressNotifier.dispose();
    super.dispose();
  }

  ExportOptions _currentOptions() {
    final effectiveFormat = _format == ScanExportFormat.pdf
        ? ScanExportFormat.pdf
        : _imageFormat;
    return ExportOptions(
      name: _nameController.text.trim().isEmpty
          ? ExportOptions.defaultNameForDate(DateTime.now())
          : _nameController.text.trim(),
      format: effectiveFormat,
      quality: _quality,
      pageSize: _pageSize,
    );
  }

  void _scheduleEstimate() {
    _estimateDebounce?.cancel();
    final generation = ++_estimateGeneration;
    _estimateDebounce = Timer(_estimateDebounceDelay, () {
      unawaited(_refreshEstimate(generation));
    });
  }

  Future<void> _refreshEstimate(int generation) async {
    final est = await ref
        .read(scannerControllerProvider.notifier)
        .estimateExportBytes(_currentOptions());
    if (!mounted || generation != _estimateGeneration) return;
    _estimatedBytesNotifier.value = est;
  }

  void _updateThrottledProgress(ScanExportInProgress event) {
    final now = DateTime.now();
    final isFirstOrLast =
        _lastProgressEmit == null ||
        event.currentPage == 0 ||
        event.currentPage >= event.totalPages;
    if (isFirstOrLast ||
        now.difference(_lastProgressEmit!) >= _progressMinInterval) {
      _lastProgressEmit = now;
      _progressNotifier.value = event;
    }
  }

  Future<void> _startExport() async {
    if (_isExporting) return;
    _lastProgressEmit = null;
    _progressNotifier.value = null;
    setState(() {
      _isExporting = true;
      _failure = null;
    });

    final controller = ref.read(scannerControllerProvider.notifier);
    final sub = controller.exportStream.listen((event) {
      if (!mounted) return;
      if (event is ScanExportInProgress) {
        _updateThrottledProgress(event);
      }
    });

    final result = await controller.exportDocument(_currentOptions());
    await sub.cancel();
    if (!mounted) return;

    _progressNotifier.value = null;
    setState(() {
      _isExporting = false;
    });

    switch (result) {
      case ScanExportSuccess():
        context.go(AppRoutes.scannerSuccess, extra: result);
      case ScanExportFailure():
        setState(() => _failure = result);
      case ScanExportCancelled():
        setState(() => _failure = null);
      case ScanExportIdle():
      case ScanExportInProgress():
        break;
    }
  }

  void _reduceQualityAndRetry() {
    final nextQuality = switch (_quality) {
      ScanQualityPreset.high => ScanQualityPreset.balanced,
      ScanQualityPreset.balanced => ScanQualityPreset.small,
      ScanQualityPreset.small => ScanQualityPreset.small,
    };
    setState(() {
      _quality = nextQuality;
      _failure = null;
    });
    _scheduleEstimate();
    unawaited(_startExport());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final sessionState = ref.watch(scannerControllerProvider);
    final pageCount = sessionState is ScannerSessionActive
        ? sessionState.session.pageCount
        : 0;

    final effectiveFormat = _format == ScanExportFormat.pdf
        ? ScanExportFormat.pdf
        : _imageFormat;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Symbols.arrow_back),
          onPressed: _isExporting ? null : () => context.pop(),
        ),
        title: const Text('Save Document'),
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
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                // File Name Field
                Text('File Name', style: textTheme.labelMedium),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: _nameController,
                  enabled: !_isExporting,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    hintText: 'Scan 2026-12-01',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Two Format Cards: PDF & Image
                Text('Format', style: textTheme.labelMedium),
                const SizedBox(height: AppSpacing.sm),
                _FormatOptionCard(
                  title: 'PDF',
                  description: 'Combine all pages into one document.',
                  icon: Symbols.picture_as_pdf,
                  selected: _format == ScanExportFormat.pdf,
                  onTap: _isExporting
                      ? null
                      : () {
                          setState(() => _format = ScanExportFormat.pdf);
                          _scheduleEstimate();
                        },
                ),
                const SizedBox(height: AppSpacing.sm),
                _FormatOptionCard(
                  title: 'Image',
                  description: 'Save pages as separate images.',
                  icon: Symbols.image,
                  selected: _format != ScanExportFormat.pdf,
                  onTap: _isExporting
                      ? null
                      : () {
                          setState(() => _format = _imageFormat);
                          _scheduleEstimate();
                        },
                ),

                if (_format != ScanExportFormat.pdf) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      for (final fmt in [
                        ScanExportFormat.jpg,
                        ScanExportFormat.png,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: ChoiceChip(
                            label: Text(fmt.label),
                            selected: _imageFormat == fmt,
                            onSelected: _isExporting
                                ? null
                                : (_) {
                                    setState(() {
                                      _imageFormat = fmt;
                                      _format = fmt;
                                    });
                                    _scheduleEstimate();
                                  },
                          ),
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: AppSpacing.lg),

                // Quality Presets
                Text('Quality', style: textTheme.labelMedium),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: ScanQualityPreset.values.map((preset) {
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: _quality == preset,
                      onSelected: _isExporting
                          ? null
                          : (_) {
                              setState(() => _quality = preset);
                              _scheduleEstimate();
                            },
                    );
                  }).toList(),
                ),

                // Expandable PDF Page Size (PDF only)
                if (_format == ScanExportFormat.pdf) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        InkWell(
                          onTap: () => setState(
                            () => _pdfOptionsExpanded = !_pdfOptionsExpanded,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'PDF Page Size (${_pageSize.label})',
                                    style: textTheme.titleSmall,
                                  ),
                                ),
                                Icon(
                                  _pdfOptionsExpanded
                                      ? Symbols.expand_less
                                      : Symbols.expand_more,
                                  color: colors.secondaryText,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_pdfOptionsExpanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              0,
                              AppSpacing.lg,
                              AppSpacing.md,
                            ),
                            child: Row(
                              children: PdfPageSize.values.map((size) {
                                return Padding(
                                  padding: const EdgeInsets.only(
                                    right: AppSpacing.sm,
                                  ),
                                  child: ChoiceChip(
                                    label: Text(size.label),
                                    selected: _pageSize == size,
                                    onSelected: _isExporting
                                        ? null
                                        : (_) => setState(
                                            () => _pageSize = size,
                                          ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.lg),

                // Export Summary Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Export Summary', style: textTheme.titleSmall),
                        const SizedBox(height: AppSpacing.sm),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _nameController,
                          builder: (context, value, _) {
                            final sanitizedName =
                                DeviceFileSaver.sanitizeFileName(
                                  value.text,
                                  fallbackBase:
                                      ExportOptions.defaultNameForDate(
                                        DateTime.now(),
                                      ),
                                );
                            return _SummaryRow(
                              label: 'Name',
                              value: sanitizedName,
                            );
                          },
                        ),
                        _SummaryRow(
                          label: 'Pages',
                          value:
                              '$pageCount ${pageCount == 1 ? 'page' : 'pages'}',
                        ),
                        _SummaryRow(
                          label: 'Format',
                          value: effectiveFormat.label,
                        ),
                        _SummaryRow(label: 'Quality', value: _quality.label),
                        ValueListenableBuilder<int?>(
                          valueListenable: _estimatedBytesNotifier,
                          builder: (context, estimatedBytes, _) {
                            if (estimatedBytes == null) {
                              return const SizedBox.shrink();
                            }
                            return _SummaryRow(
                              label: 'Estimated size',
                              value:
                                  'about ${FileFormatUtils.formatBytes(estimatedBytes)}',
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                if (_failure != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_failure!.friendlyMessage} ${_failure!.nextAction}',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            TextButton(
                              onPressed: _startExport,
                              child: const Text('Retry'),
                            ),
                            if (_failure!.canReduceQuality &&
                                _quality != ScanQualityPreset.small)
                              TextButton(
                                onPressed: _reduceQualityAndRetry,
                                child: const Text('Reduce Quality'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                if (_isExporting) ...[
                  const SizedBox(height: AppSpacing.lg),
                  RepaintBoundary(
                    child: ValueListenableBuilder<ScanExportInProgress?>(
                      valueListenable: _progressNotifier,
                      builder: (context, progress, _) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LinearProgressIndicator(
                              value: progress?.fraction,
                              minHeight: 6,
                              backgroundColor: colors.border,
                              color: colors.primary,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              progress != null && progress.currentPage > 0
                                  ? 'Saving page ${progress.currentPage} of ${progress.totalPages}...'
                                  : 'Preparing document...',
                              style: textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                if (_isExporting)
                  OutlinedButton(
                    onPressed: () => ref
                        .read(scannerControllerProvider.notifier)
                        .cancelExport(),
                    child: const Text('Cancel'),
                  )
                else
                  FilledButton.icon(
                    onPressed: pageCount > 0 ? _startExport : null,
                    icon: const Icon(Symbols.save),
                    label: const Text('Save Document'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormatOptionCard extends StatelessWidget {
  const _FormatOptionCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(
          color: selected ? colors.primary : colors.border,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.selectedBackground
                      : colors.background,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(
                  icon,
                  color: selected ? colors.primary : colors.secondaryText,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleMedium),
                    Text(
                      description,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Symbols.radio_button_checked
                    : Symbols.radio_button_unchecked,
                color: selected ? colors.primary : colors.secondaryText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: colors.secondaryText),
          ),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              style: AppTypography.mono(
                color: colors.primaryText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
