import 'dart:async';
import 'dart:io';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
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
import 'package:share_plus/share_plus.dart';

/// Screen 5 – Export Success: Displays saved document details, location,
/// Share Document, Open Document, and Scan Another Document.
class ScannerSuccessScreen extends ConsumerStatefulWidget {
  const ScannerSuccessScreen({this.result, super.key});

  final ScanExportSuccess? result;

  @override
  ConsumerState<ScannerSuccessScreen> createState() =>
      _ScannerSuccessScreenState();
}

class _ScannerSuccessScreenState extends ConsumerState<ScannerSuccessScreen> {
  String? _actionError;

  Future<void> _openFirst(ScanExportSuccess res) async {
    if (res.savedFiles.isEmpty) return;
    setState(() => _actionError = null);
    try {
      await ref
          .read(fileSaverProvider)
          .openFile(res.savedFiles.first, mimeType: res.format.mimeType);
    } on AppError catch (e) {
      if (mounted) {
        setState(() => _actionError = '${e.friendlyMessage} ${e.nextAction}');
      }
    } on Object {
      if (mounted) {
        setState(() => _actionError = 'Could not open this document.');
      }
    }
  }

  Future<void> _shareAll(ScanExportSuccess res) async {
    if (res.savedFiles.isEmpty) return;
    setState(() => _actionError = null);
    try {
      if (res.savedFiles.length == 1) {
        await ref
            .read(fileSaverProvider)
            .shareFile(res.savedFiles.first, mimeType: res.format.mimeType);
      } else if (!Platform.isAndroid) {
        final xFiles = res.savedFiles
            .map(
              (f) => XFile(f.uri, name: f.name, mimeType: res.format.mimeType),
            )
            .toList();
        await SharePlus.instance.share(
          ShareParams(files: xFiles, text: 'Scanned with Convertly'),
        );
      } else {
        // On Android 10+ URIs are content://; share first via FileSaver platform channel.
        await ref
            .read(fileSaverProvider)
            .shareFile(res.savedFiles.first, mimeType: res.format.mimeType);
      }
    } on AppError catch (e) {
      if (mounted) {
        setState(() => _actionError = '${e.friendlyMessage} ${e.nextAction}');
      }
    } on Object {
      if (mounted) {
        setState(() => _actionError = 'Could not share this document.');
      }
    }
  }

  Future<void> _scanAnother() async {
    await ref.read(scannerControllerProvider.notifier).discardSession();
    if (mounted) {
      context.go(AppRoutes.scannerCamera);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final res = widget.result;

    if (res == null || res.savedFiles.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Document Saved')),
        body: Center(
          child: FilledButton(
            onPressed: _scanAnother,
            child: const Text('Scan Another Document'),
          ),
        ),
      );
    }

    final firstFile = res.savedFiles.first;
    final multiImage = res.savedFiles.length > 1;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Document Saved'),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Symbols.close),
            onPressed: () => context.go(AppRoutes.home),
          ),
        ],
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
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                Center(
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: colors.selectedBackground,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Symbols.check_circle,
                      size: 44,
                      color: colors.success,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Document Saved',
                  style: textTheme.headlineLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          res.displayName,
                          style: AppTypography.mono(
                            color: colors.primaryText,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${res.format.label} • ${res.pageCount} '
                          '${res.pageCount == 1 ? 'page' : 'pages'} • '
                          '${FileFormatUtils.formatBytes(res.totalBytes)}',
                          style: AppTypography.mono(
                            color: colors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          multiImage
                              ? '${firstFile.feedbackMessage} (Open opens the first image)'
                              : firstFile.feedbackMessage,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (_actionError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Text(
                      _actionError!,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                FilledButton.icon(
                  onPressed: () => _shareAll(res),
                  icon: const Icon(Symbols.share),
                  label: const Text('Share Document'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () => _openFirst(res),
                  icon: const Icon(Symbols.open_in_new),
                  label: const Text('Open Document'),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextButton(
                  onPressed: _scanAnother,
                  child: const Text('Scan Another Document'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
