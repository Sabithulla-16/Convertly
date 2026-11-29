import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/features/home/application/file_validation_service.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/widgets/skeleton_box.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

/// Screen 01 – Home: Main entry point for file selection and quick tools.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.initialOffline = false});

  final bool initialOffline;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _inlineError;
  String? _inlineActionHint;
  FileMagicMismatch? _magicMismatch;
  String? _permissionDeniedSource;
  bool _isPicking = false;

  void _clearFeedback() {
    setState(() {
      _inlineError = null;
      _inlineActionHint = null;
      _magicMismatch = null;
      _permissionDeniedSource = null;
    });
  }

  Future<void> _pickFile({required bool photos}) async {
    if (_isPicking) return;
    _clearFeedback();
    setState(() => _isPicking = true);

    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.light(enabled: haptics));

    final picker = ref.read(filePickerServiceProvider);
    final outcome = photos
        ? await picker.pickPhoto()
        : await picker.pickAnyFile();

    if (!mounted) return;
    setState(() => _isPicking = false);

    switch (outcome) {
      case FilePickCancelled():
        return;
      case FilePickPermissionDenied(:final sourceName):
        setState(() {
          _permissionDeniedSource = sourceName;
        });
        _announce('Permission to access $sourceName was denied.');
      case FilePickFailure(:final message):
        setState(() {
          _inlineError = message;
          _inlineActionHint = 'Try selecting the file again.';
        });
        _announce(message);
      case FilePickSuccess(:final file):
        _validateAndProceed(file);
    }
  }

  void _validateAndProceed(
    PickedFileInfo file, {
    bool ignoreMagicMismatch = false,
  }) {
    final formatsService = ref.read(formatsServiceProvider);
    final validator = FileValidationService(formatsService);
    final result = validator.validate(
      file,
      ignoreMagicMismatch: ignoreMagicMismatch,
    );

    switch (result) {
      case FileValidationSuccess(:final file):
        _clearFeedback();
        ref
            .read(conversionControllerProvider.notifier)
            .selectFile(
              filename: file.filename,
              sizeBytes: file.sizeBytes,
              sourceFormat: file.declaredExtension,
            );
        unawaited(context.push(AppRoutes.setup, extra: file));
      case FileMagicMismatch():
        setState(() {
          _magicMismatch = result;
        });
        _announce(
          'This file looks like ${result.sniffedExtension.toUpperCase()} '
          'but ends in .${result.declaredExtension}.',
        );
      case FileEmptyError(:final filename):
        setState(() {
          _inlineError = '"$filename" is empty (0 bytes).';
          _inlineActionHint = 'Choose a non-empty file.';
        });
        _announce('The selected file is empty.');
      case FileTooLargeError():
        setState(() {
          _inlineError = result.message;
          _inlineActionHint = 'Choose a smaller file.';
        });
        _announce(result.message);
      case FileUnsupportedError(:final extension, :final suggestions):
        final extLabel = extension.isEmpty
            ? 'Files without an extension'
            : '.${extension.toUpperCase()} files';
        final suggestionText = suggestions.isEmpty
            ? 'Try one of the supported formats below.'
            : 'Closest supported formats: ${suggestions.join(', ')}.';
        setState(() {
          _inlineError = '$extLabel are not supported.';
          _inlineActionHint = suggestionText;
        });
        _announce('$extLabel are not supported.');
    }
  }

  void _applyMagicFix() {
    final mismatch = _magicMismatch;
    if (mismatch == null) return;
    final validator = FileValidationService(ref.read(formatsServiceProvider));
    final fixed = validator.applyExtensionFix(
      mismatch.file,
      mismatch.sniffedExtension,
    );
    _validateAndProceed(fixed, ignoreMagicMismatch: true);
  }

  Future<void> _openAppSettings() async {
    if (kIsWeb) {
      setState(() {
        _inlineActionHint =
            'Enable file/photo access in your browser site settings and try again.';
      });
      return;
    }
    final uri = Uri.parse('app-settings:');
    await launchUrl(uri);
  }

  void _announce(String message) {
    if (!mounted) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final formatsService = ref.watch(formatsServiceProvider);
    final serverState = ref.watch(serverStatusProvider);

    final isOffline =
        widget.initialOffline ||
        serverState is ServerOffline ||
        (formatsState is FormatsLoaded && formatsState.isOfflineCache);
    final maxMb = formatsService.overallMaxFileSizeMb;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 32),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                'Convertly',
                style: textTheme.headlineSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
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
                if (isOffline) ...[
                  _OfflineBanner(
                    onRetry: () {
                      unawaited(
                        ref.read(serverStatusProvider.notifier).retry(),
                      );
                      unawaited(
                        ref
                            .read(formatsCatalogProvider.notifier)
                            .load(forceRefresh: true),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                // Welcome Section
                Text.rich(
                  TextSpan(
                    style: textTheme.headlineLarge,
                    children: [
                      const TextSpan(text: 'What would you like to '),
                      TextSpan(
                        text: 'convert',
                        style: TextStyle(color: colors.primary),
                      ),
                      const TextSpan(text: '?'),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Your files, transformed in seconds.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Main Upload Card
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.xlAll,
                    side: BorderSide(color: colors.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: colors.selectedBackground,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: Icon(
                            Symbols.upload_file,
                            size: 30,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Choose your files',
                          style: textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Convert documents, images, PDFs and more.',
                          style: textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton.icon(
                          onPressed: _isPicking
                              ? null
                              : () => _pickFile(photos: false),
                          icon: const Icon(Symbols.add_circle),
                          label: Text(
                            _isPicking ? 'Opening...' : 'Select Files',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Maximum file size: $maxMb MB',
                          style: textTheme.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        if (MediaQuery.textScalerOf(context).scale(1) > 1.35)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _isPicking
                                    ? null
                                    : () => _pickFile(photos: false),
                                icon: const Icon(Symbols.folder_open, size: 18),
                                label: const Text('Browse Files'),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              OutlinedButton.icon(
                                onPressed: _isPicking
                                    ? null
                                    : () => _pickFile(photos: true),
                                icon: const Icon(
                                  Symbols.photo_library,
                                  size: 18,
                                ),
                                label: const Text('Photos'),
                              ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isPicking
                                      ? null
                                      : () => _pickFile(photos: false),
                                  icon: const Icon(
                                    Symbols.folder_open,
                                    size: 18,
                                  ),
                                  label: const Text('Browse Files'),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isPicking
                                      ? null
                                      : () => _pickFile(photos: true),
                                  icon: const Icon(
                                    Symbols.photo_library,
                                    size: 18,
                                  ),
                                  label: const Text('Photos'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),

                // Inline Validation / Mismatch / Permission Feedback
                if (_magicMismatch != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _MagicMismatchBanner(
                    mismatch: _magicMismatch!,
                    onFix: _applyMagicFix,
                    onKeep: () => _validateAndProceed(
                      _magicMismatch!.file,
                      ignoreMagicMismatch: true,
                    ),
                  ),
                ],
                if (_permissionDeniedSource != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _InlineAlertCard(
                    title: 'Permission needed',
                    message:
                        'Convertly needs access to $_permissionDeniedSource to pick your file.',
                    isError: false,
                    actionLabel: 'Open Settings',
                    onAction: _openAppSettings,
                    onDismiss: _clearFeedback,
                  ),
                ],
                if (_inlineError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _InlineAlertCard(
                    title: _inlineError!,
                    message: _inlineActionHint ?? 'Choose another file.',
                    isError: true,
                    actionLabel: 'Choose another file',
                    onAction: () => _pickFile(photos: false),
                    onDismiss: _clearFeedback,
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                // Quick Tools Section
                Text('Quick Tools', style: textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Popular conversions, ready to use.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                _QuickToolsGrid(
                  pdfOperations: ToolOperationsCatalog.supportedForCategory(
                    FormatCategory.pdf,
                    formatsService,
                  ),
                  onOpenCategory: (categoryId) {
                    final haptics = ref.read(hapticsEnabledProvider);
                    unawaited(HapticsHelper.selection(enabled: haptics));
                    unawaited(context.push('${AppRoutes.tools}/$categoryId'));
                  },
                ),

                const SizedBox(height: AppSpacing.xl),

                // Supported Formats Section
                Text(
                  'SUPPORTS POPULAR FORMATS',
                  style: textTheme.labelSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                _SupportedFormatsSection(
                  formatsState: formatsState,
                  onRetry: () => ref
                      .read(formatsCatalogProvider.notifier)
                      .load(forceRefresh: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.warningContainer,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Symbols.cloud_off, size: 20, color: colors.onWarningContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Offline mode • Showing cached formats',
              style: textTheme.bodySmall?.copyWith(
                color: colors.onWarningContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _MagicMismatchBanner extends StatelessWidget {
  const _MagicMismatchBanner({
    required this.mismatch,
    required this.onFix,
    required this.onKeep,
  });

  final FileMagicMismatch mismatch;
  final VoidCallback onFix;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final sniffedUpper = mismatch.sniffedExtension.toUpperCase();
    final declaredUpper = mismatch.declaredExtension.isEmpty
        ? 'no extension'
        : '.${mismatch.declaredExtension.toUpperCase()}';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.warningContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Symbols.warning, size: 20, color: colors.onWarningContainer),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'File content mismatch',
                  style: textTheme.titleMedium?.copyWith(
                    color: colors.onWarningContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'This file looks like $sniffedUpper content, even though it has $declaredUpper.',
            style: textTheme.bodySmall?.copyWith(
              color: colors.onWarningContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton(
                onPressed: onFix,
                child: Text('Use .${mismatch.sniffedExtension} instead'),
              ),
              OutlinedButton(
                onPressed: onKeep,
                child: const Text('Keep current name'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineAlertCard extends StatelessWidget {
  const _InlineAlertCard({
    required this.title,
    required this.message,
    required this.isError,
    required this.actionLabel,
    required this.onAction,
    required this.onDismiss,
  });

  final String title;
  final String message;
  final bool isError;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final bg = isError ? colors.errorContainer : colors.infoContainer;
    final fg = isError ? colors.onErrorContainer : colors.onInfoContainer;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.lgAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isError ? Symbols.error : Symbols.info,
                size: 20,
                color: fg,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(color: fg),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                icon: Icon(Symbols.close, size: 18, color: fg),
                onPressed: onDismiss,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(message, style: textTheme.bodySmall?.copyWith(color: fg)),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: onAction,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _QuickToolsGrid extends StatelessWidget {
  const _QuickToolsGrid({
    required this.pdfOperations,
    required this.onOpenCategory,
  });

  final List<ToolOperation> pdfOperations;
  final ValueChanged<String> onOpenCategory;

  static const List<({String id, String title, String subtitle, IconData icon})>
  _items = [
    (
      id: 'pdf',
      title: 'PDF Tools',
      subtitle: 'Convert PDF documents',
      icon: Symbols.picture_as_pdf,
    ),
    (
      id: 'image',
      title: 'Image Converter',
      subtitle: 'JPG, PNG, WEBP & more',
      icon: Symbols.image,
    ),
    (
      id: 'office',
      title: 'Office Converter',
      subtitle: 'Word, Excel & PowerPoint',
      icon: Symbols.description,
    ),
    (
      id: 'data',
      title: 'Data Converter',
      subtitle: 'CSV, JSON, XML & YAML',
      icon: Symbols.data_object,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - AppSpacing.md) / 2;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: _items.map((item) {
            return SizedBox(
              width: itemWidth,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onOpenCategory(item.id),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: context.appColors.selectedBackground,
                            borderRadius: AppRadius.smAll,
                          ),
                          child: Icon(
                            item.icon,
                            size: 20,
                            color: context.appColors.primary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          item.title,
                          style: Theme.of(context).textTheme.labelLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          item.id == 'pdf' && pdfOperations.isNotEmpty
                              ? '${pdfOperations.take(3).map((op) => op.name.replaceFirst(' PDF', '').replaceFirst(' Pages', '')).join(', ')} & more'
                              : item.subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _SupportedFormatsSection extends StatelessWidget {
  const _SupportedFormatsSection({
    required this.formatsState,
    required this.onRetry,
  });

  final FormatsCatalogState formatsState;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    switch (formatsState) {
      case FormatsLoading():
        return const Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            SkeletonBox(width: 48, height: 28),
            SkeletonBox(width: 48, height: 28),
            SkeletonBox(width: 52, height: 28),
            SkeletonBox(width: 56, height: 28),
            SkeletonBox(width: 56, height: 28),
            SkeletonBox(width: 48, height: 28),
          ],
        );
      case FormatsError(:final error):
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Icon(Symbols.error, color: colors.error, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    error.friendlyMessage,
                    style: textTheme.bodySmall,
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        );
      case FormatsLoaded(:final catalog):
        final formats =
            catalog.bySource.keys.map((e) => e.toUpperCase()).toList()..sort();
        if (formats.isEmpty) {
          return Center(
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Symbols.refresh, size: 18),
              label: const Text('No formats found. Tap to refresh'),
            ),
          );
        }
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: formats.map((fmt) {
            return Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.smAll,
                border: Border.all(color: colors.border),
              ),
              child: Text(
                fmt,
                style: AppTypography.mono(
                  color: colors.primaryText,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        );
    }
  }
}
