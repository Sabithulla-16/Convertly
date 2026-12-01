import 'dart:async';
import 'dart:io';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_record.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Scanner Home tab: entry point for Camera, Gallery multi-import, and Recent Scans.
class ScannerHomeScreen extends ConsumerStatefulWidget {
  const ScannerHomeScreen({super.key});

  @override
  ConsumerState<ScannerHomeScreen> createState() => _ScannerHomeScreenState();
}

class _ScannerHomeScreenState extends ConsumerState<ScannerHomeScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _isImporting = false;

  Future<void> _uploadFromGallery() async {
    if (_isImporting) return;
    setState(() => _isImporting = true);
    try {
      final picked = await _imagePicker.pickMultiImage();
      if (picked.isEmpty || !mounted) return;

      final notifier = ref.read(scannerControllerProvider.notifier);
      final toImport = picked.take(ScanLimits.maxPages).toList();
      final skipped = picked.length - toImport.length;
      if (skipped > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${toImport.length} photos ($skipped skipped due to the 30-page limit).',
            ),
          ),
        );
      }

      var savedAny = false;
      for (var i = 0; i < toImport.length; i++) {
        if (!mounted) return;
        final page = await notifier.addPageFromFile(toImport[i].path);
        if (!mounted) return;
        if (page == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Skipped an unreadable image.')),
          );
          continue;
        }
        savedAny = true;
        final stop = await context.push<bool>(
          '${AppRoutes.scannerCrop}/${page.id}?isNew=1&queueIndex=${i + 1}&queueTotal=${toImport.length}',
        );
        if (stop == true) break;
      }

      if (savedAny && mounted) {
        final current = ref.read(scannerControllerProvider);
        if (current is ScannerSessionActive &&
            current.session.pages.isNotEmpty) {
          unawaited(context.push(AppRoutes.scannerCamera));
        }
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not import selected photos.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _openRecord(ScanRecord record) async {
    final savedFile = SavedFile(
      displayLocation: record.displayLocation,
      uri: record.uri,
      name: record.name,
      sizeBytes: record.sizeBytes,
    );
    final mime = DeviceFileSaver.mimeTypeForFilename(
      'file.${record.format}',
    );
    try {
      await ref.read(fileSaverProvider).openFile(savedFile, mimeType: mime);
    } on AppError {
      if (!mounted) return;
      _showMissingFileDialog(record);
    } on Object {
      if (!mounted) return;
      _showMissingFileDialog(record);
    }
  }

  Future<void> _shareRecord(ScanRecord record) async {
    final savedFile = SavedFile(
      displayLocation: record.displayLocation,
      uri: record.uri,
      name: record.name,
      sizeBytes: record.sizeBytes,
    );
    final mime = DeviceFileSaver.mimeTypeForFilename(
      'file.${record.format}',
    );
    try {
      await ref.read(fileSaverProvider).shareFile(savedFile, mimeType: mime);
    } on Object {
      if (!mounted) return;
      _showMissingFileDialog(record);
    }
  }

  void _showMissingFileDialog(ScanRecord record) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('File not found'),
          content: Text(
            '"${record.name}" may have been moved or deleted from ${record.displayLocation}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(
                  ref
                      .read(recentScansProvider.notifier)
                      .removeRecord(record.id),
                );
              },
              child: const Text('Remove from list'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(ScanRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove from recent scans?'),
        content: const Text(
          'This removes the entry from your list without deleting the saved file.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(recentScansProvider.notifier).removeRecord(record.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final recentAsync = ref.watch(recentScansProvider);

    return Scaffold(
      backgroundColor: colors.background,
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
                Text.rich(
                  TextSpan(
                    style: textTheme.headlineLarge,
                    children: [
                      const TextSpan(text: 'Document '),
                      TextSpan(
                        text: 'Scanner',
                        style: TextStyle(color: colors.primary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Capture pages or import photos offline and save as PDF or images.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Primary Actions
                FilledButton.icon(
                  onPressed: _isImporting
                      ? null
                      : () => context.push(AppRoutes.scannerCamera),
                  icon: const Icon(Symbols.photo_camera),
                  label: const Text('Scan with Camera'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _isImporting ? null : _uploadFromGallery,
                  icon: const Icon(Symbols.photo_library),
                  label: Text(
                    _isImporting ? 'Importing...' : 'Upload from Gallery',
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),
                Text('RECENT SCANS', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.sm),

                recentAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, _) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          Text(
                            'Could not load recent scans.',
                            style: textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextButton(
                            onPressed: () => ref
                                .read(recentScansProvider.notifier)
                                .refresh(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  data: (records) {
                    if (records.isEmpty) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            children: [
                              Icon(
                                Symbols.document_scanner,
                                size: 40,
                                color: colors.secondaryText,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No recent scans yet',
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Saved scans will appear here on your device.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.secondaryText,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return Column(
                      children: records.map((rec) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: _RecentScanTile(
                            record: rec,
                            onTap: () => _openRecord(rec),
                            onOpen: () => _openRecord(rec),
                            onShare: () => _shareRecord(rec),
                            onRemove: () => _confirmRemove(rec),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentScanTile extends StatelessWidget {
  const _RecentScanTile({
    required this.record,
    required this.onTap,
    required this.onOpen,
    required this.onShare,
    required this.onRemove,
  });

  final ScanRecord record;
  final VoidCallback onTap;
  final VoidCallback onOpen;
  final VoidCallback onShare;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final thumbPath = record.thumbnailPath;
    final hasThumb = thumbPath != null && File(thumbPath).existsSync();
    final dateStr =
        '${record.createdAt.year}-${record.createdAt.month.toString().padLeft(2, '0')}-${record.createdAt.day.toString().padLeft(2, '0')}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.selectedBackground,
                  borderRadius: AppRadius.smAll,
                  border: Border.all(color: colors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: hasThumb
                    ? Image.file(File(thumbPath), fit: BoxFit.cover)
                    : Icon(
                        Symbols.description,
                        color: colors.primary,
                      ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.name,
                      style: textTheme.titleSmall?.copyWith(
                        color: colors.primaryText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${record.pageCount} ${record.pageCount == 1 ? 'page' : 'pages'} • '
                      '${FileFormatUtils.formatBytes(record.sizeBytes)} • $dateStr',
                      style: AppTypography.mono(
                        color: colors.secondaryText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More options',
                icon: const Icon(Symbols.more_vert),
                onSelected: (value) {
                  switch (value) {
                    case 'open':
                      onOpen();
                    case 'share':
                      onShare();
                    case 'remove':
                      onRemove();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'open', child: Text('Open')),
                  PopupMenuItem(value: 'share', child: Text('Share')),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove from list'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
