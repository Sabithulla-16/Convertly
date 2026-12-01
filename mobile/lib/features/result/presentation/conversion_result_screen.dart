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
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 04 – Conversion Result: Download, open, or share the converted file.
class ConversionResultScreen extends ConsumerStatefulWidget {
  const ConversionResultScreen({
    super.key,
    this.job,
    this.nowProvider,
  });

  final ConversionJob? job;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<ConversionResultScreen> createState() =>
      _ConversionResultScreenState();
}

class _ConversionResultScreenState
    extends ConsumerState<ConversionResultScreen> {
  Timer? _expiryTimer;
  Duration _remaining = Duration.zero;
  bool _isDownloading = false;
  double? _downloadProgress;
  SavedFile? _savedFile;
  int? _downloadedBytes;
  String? _downloadError;

  bool get _isLocalJob => widget.job?.id.startsWith('local_') ?? false;

  @override
  void initState() {
    super.initState();
    final job = widget.job;
    if (_isLocalJob && job != null) {
      _downloadedBytes = job.sizeBytes;
      final outputPath = job.outputPath;
      if (outputPath != null &&
          outputPath.isNotEmpty &&
          !File(outputPath).existsSync()) {
        _savedFile = SavedFile(
          displayLocation: Platform.isIOS
              ? 'Files > Convertly'
              : 'Downloads/Convertly',
          uri: outputPath,
          name: _convertedFilename(job),
          sizeBytes: job.sizeBytes,
        );
      } else {
        unawaited(_saveLocalOutput(job));
      }
    } else {
      _updateRemaining();
      _expiryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) _updateRemaining();
      });
    }
  }

  Future<void> _saveLocalOutput(ConversionJob job) async {
    final outputPath = job.outputPath;
    if (outputPath == null || outputPath.isEmpty) return;
    if (!File(outputPath).existsSync()) return;

    final outputName = _convertedFilename(job);
    final mimeType = DeviceFileSaver.mimeTypeForFilename(outputName);
    try {
      final saved = await ref
          .read(fileSaverProvider)
          .saveFile(
            tempFilePath: outputPath,
            displayName: outputName,
            mimeType: mimeType,
          );
      if (!mounted) return;
      setState(() {
        _savedFile = saved;
        _downloadedBytes = saved.sizeBytes;
        _downloadError = null;
      });
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadError = '${e.friendlyMessage} ${e.nextAction}';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _downloadError = 'Could not save the converted file. Please try again.';
      });
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  DateTime _nowUtc() => (widget.nowProvider?.call() ?? DateTime.now()).toUtc();

  void _updateRemaining() {
    final job = widget.job;
    if (job == null) return;
    final diff = job.expiresAt.toUtc().difference(_nowUtc());
    setState(() {
      _remaining = diff.isNegative ? Duration.zero : diff;
    });
  }

  bool get _isExpired {
    final job = widget.job;
    if (job == null) return true;
    if (_isLocalJob) return false;
    return job.expiresAt.toUtc().isBefore(_nowUtc()) ||
        job.downloadUrl == null ||
        job.downloadUrl!.isEmpty;
  }

  String _convertedFilename(ConversionJob job) {
    final ext = FileFormatUtils.extractExtension(job.originalFilename);
    final stem =
        ext.isNotEmpty && job.originalFilename.toLowerCase().endsWith('.$ext')
        ? job.originalFilename.substring(
            0,
            job.originalFilename.length - ext.length - 1,
          )
        : job.originalFilename;
    final outExt =
        job.outputPath != null &&
            job.outputPath!.toLowerCase().endsWith('.zip')
        ? 'zip'
        : job.targetFormat;
    return '$stem.$outExt';
  }

  String _formatExpiry(Duration remaining) {
    if (remaining <= Duration.zero) return 'Expired';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    if (hours > 0) {
      return 'Deleted in ${hours}h ${minutes}m';
    }
    return 'Deleted in ${minutes}m';
  }

  Future<SavedFile?> _downloadFile(ConversionJob job) async {
    if (_isDownloading || _isExpired) return _savedFile;
    if (_isLocalJob) {
      await _saveLocalOutput(job);
      return _savedFile;
    }
    final url = job.downloadUrl;
    if (url == null || url.isEmpty) return null;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
      _downloadError = null;
    });

    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.light(enabled: haptics));

    final outputName = _convertedFilename(job);
    final mimeType = DeviceFileSaver.mimeTypeForFilename(outputName);

    int? measuredBytes;
    try {
      final saved = await ref
          .read(downloadServiceProvider)
          .downloadFile(
            url: url,
            filename: outputName,
            mimeType: mimeType,
            onProgress: (received, total) {
              if (total > 0) {
                measuredBytes = total;
              } else if (received > 0) {
                measuredBytes = received;
              }
              if (!mounted) return;
              setState(() {
                _downloadProgress = total > 0
                    ? (received / total).clamp(0.0, 1.0)
                    : null;
              });
            },
          );
      if (!mounted) return saved;
      setState(() {
        _isDownloading = false;
        _downloadProgress = 1.0;
        _savedFile = saved;
        _downloadedBytes = saved.sizeBytes > 0
            ? saved.sizeBytes
            : measuredBytes;
      });
      unawaited(HapticsHelper.medium(enabled: haptics));
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          'File downloaded. ${saved.feedbackMessage}.',
          Directionality.of(context),
        ),
      );
      return saved;
    } on AppError catch (e) {
      if (!mounted) return null;
      setState(() {
        _isDownloading = false;
        _downloadError = '${e.friendlyMessage} ${e.nextAction}';
      });
      return null;
    } on Object {
      if (!mounted) return null;
      setState(() {
        _isDownloading = false;
        _downloadError = 'Download failed. Please try again.';
      });
      return null;
    }
  }

  Future<void> _handleOpen(ConversionJob job) async {
    final saved = _savedFile;
    if (saved == null) return;
    final mimeType = DeviceFileSaver.mimeTypeForFilename(saved.name);
    try {
      await ref
          .read(downloadServiceProvider)
          .openFile(saved, mimeType: mimeType);
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadError = '${e.friendlyMessage} ${e.nextAction}';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _downloadError = 'Could not open this file on your device.';
      });
    }
  }

  Future<void> _handleShare(ConversionJob job) async {
    final saved = _savedFile ?? await _downloadFile(job);
    if (saved == null || !mounted) return;
    final mimeType = DeviceFileSaver.mimeTypeForFilename(saved.name);
    try {
      await ref
          .read(downloadServiceProvider)
          .shareFile(saved, mimeType: mimeType);
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadError = '${e.friendlyMessage} ${e.nextAction}';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _downloadError = 'Could not share this file. Please try again.';
      });
    }
  }

  Future<void> _convertAnother() async {
    await ref.read(conversionControllerProvider.notifier).reset();
    if (mounted) {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    if (job == null || job.status != BackendJobStatus.done) {
      return Scaffold(
        appBar: AppBar(title: const Text('Result')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No completed conversion found.',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: _convertAnother,
                  child: const Text('Back to Home'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final outputName = _convertedFilename(job);
    final expired = _isExpired;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Conversion Result'),
        actions: [
          IconButton(
            tooltip: 'Close and return to Home',
            icon: const Icon(Symbols.close),
            onPressed: _convertAnother,
          ),
          const SizedBox(width: AppSpacing.xs),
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
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                // Success Illustration
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: colors.selectedBackground,
                          borderRadius: AppRadius.xlAll,
                          border: Border.all(color: colors.border),
                        ),
                        child: Icon(
                          Symbols.description,
                          size: 44,
                          color: colors.primary,
                        ),
                      ),
                      Positioned(
                        right: -6,
                        bottom: -6,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.background,
                              width: 2.5,
                            ),
                          ),
                          child: Icon(
                            Symbols.check,
                            size: 18,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  expired ? 'Download link expired' : 'Your file is ready!',
                  style: textTheme.headlineLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  expired
                      ? 'Files are deleted 24 hours after upload.'
                      : 'Your conversion was completed successfully.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),

                // Converted File Info Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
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
                              ),
                              child: Icon(
                                Symbols.article,
                                color: colors.primary,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    FileFormatUtils.truncateMiddle(outputName),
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
                                    '${job.targetFormat.toUpperCase()} • ${job.sourceFormat.toUpperCase()} → ${job.targetFormat.toUpperCase()}',
                                    style: AppTypography.mono(
                                      color: colors.secondaryText,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm,
                                      vertical: AppSpacing.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.selectedBackground,
                                      borderRadius: AppRadius.fullAll,
                                    ),
                                    child: Text(
                                      'Completed',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (job.sizeBytes > 0) ...[
                          const SizedBox(height: AppSpacing.md),
                          _SizeComparisonRow(
                            originalBytes: job.sizeBytes,
                            newBytes: _downloadedBytes,
                          ),
                        ],
                        if (_savedFile != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            _savedFile!.feedbackMessage,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.secondaryText,
                            ),
                          ),
                        ],
                        if (job.warnings.isNotEmpty) ...[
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
                                  Symbols.warning,
                                  size: 18,
                                  color: colors.onWarningContainer,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    job.warnings.join(' '),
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

                if (_downloadError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Symbols.error,
                          color: colors.onErrorContainer,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _downloadError!,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _downloadFile(job),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                if (_isDownloading) ...[
                  ClipRRect(
                    borderRadius: AppRadius.fullAll,
                    child: LinearProgressIndicator(
                      value: _downloadProgress,
                      minHeight: 8,
                      backgroundColor: colors.border,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _downloadProgress != null
                        ? 'Downloading... ${(_downloadProgress! * 100).round()}%'
                        : 'Downloading...',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // Primary Download / Open Button
                if (_savedFile == null)
                  FilledButton.icon(
                    onPressed: expired || _isDownloading
                        ? null
                        : () => _downloadFile(job),
                    icon: const Icon(Symbols.download),
                    label: const Text('Download File'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => _handleOpen(job),
                    icon: const Icon(Symbols.open_in_new),
                    label: const Text('Open File'),
                  ),

                const SizedBox(height: AppSpacing.sm),

                // Share Button
                OutlinedButton.icon(
                  onPressed: expired || _isDownloading
                      ? null
                      : () => _handleShare(job),
                  icon: const Icon(Symbols.share),
                  label: const Text('Share File'),
                ),

                if (!_isLocalJob) ...[
                  const SizedBox(height: AppSpacing.lg),

                  // Expiry Notice (server-hosted files only)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Symbols.schedule,
                        size: 16,
                        color: expired ? colors.error : colors.secondaryText,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          expired
                              ? 'Download link expired'
                              : '${_formatExpiry(_remaining)} • Temporary link',
                          style: textTheme.bodySmall?.copyWith(
                            color: expired
                                ? colors.error
                                : colors.secondaryText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: AppSpacing.lg),

                TextButton(
                  onPressed: _convertAnother,
                  child: const Text('Convert another file'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SizeComparisonRow extends StatelessWidget {
  const _SizeComparisonRow({
    required this.originalBytes,
    required this.newBytes,
  });

  final int originalBytes;
  final int? newBytes;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final origStr = FileFormatUtils.formatBytes(originalBytes);

    if (newBytes == null) {
      return Text(
        'Original size: $origStr',
        style: AppTypography.mono(
          color: colors.secondaryText,
          fontSize: 12,
        ),
      );
    }

    final newStr = FileFormatUtils.formatBytes(newBytes!);
    final isSmaller = newBytes! < originalBytes;
    final pctSaved = isSmaller && originalBytes > 0
        ? (((originalBytes - newBytes!) / originalBytes) * 100).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isSmaller
              ? 'Original: $origStr  →  New: $newStr ($pctSaved% smaller)'
              : 'Original: $origStr  →  New: $newStr',
          style: AppTypography.mono(
            color: isSmaller ? colors.primary : colors.primaryText,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (!isSmaller) ...[
          const SizedBox(height: AppSpacing.xs),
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
                  size: 16,
                  color: colors.onWarningContainer,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'The new file ($newStr) is not smaller than the original ($origStr).',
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
    );
  }
}
