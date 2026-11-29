import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/wakelock_service.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 03 – Conversion Processing: Upload, job creation, and live status tracking.
class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({
    super.key,
    this.input,
    this.multiInput,
  });

  final ConversionInput? input;
  final MultiFileConversionInput? multiInput;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen> {
  bool _navigatedToResult = false;
  late final WakelockService _wakelock;

  @override
  void initState() {
    super.initState();
    _wakelock = ref.read(wakelockServiceProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_wakelock.enable());
      final multi = widget.multiInput;
      final input = widget.input;
      if (multi != null && multi.inputs.isNotEmpty) {
        unawaited(
          ref
              .read(conversionControllerProvider.notifier)
              .startMultiFileConversion(
                multi.inputs,
                extraOptions: multi.extraOptions,
              ),
        );
      } else if (input != null) {
        unawaited(
          ref
              .read(conversionControllerProvider.notifier)
              .startConversion(input),
        );
      } else {
        unawaited(
          ref
              .read(conversionControllerProvider.notifier)
              .resumePersistedJobIfAny(),
        );
      }
    });
  }

  @override
  void dispose() {
    unawaited(_wakelock.disable());
    super.dispose();
  }

  bool _isActiveState(ConversionState state) {
    return state is ConversionValidating ||
        state is ConversionWakingServer ||
        state is ConversionUploading ||
        state is ConversionCreatingJob ||
        state is ConversionQueued ||
        state is ConversionProcessing;
  }

  Future<void> _confirmCancel() async {
    final current = ref.read(conversionControllerProvider);
    if (!_isActiveState(current)) {
      if (mounted) context.pop();
      return;
    }

    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel conversion?'),
        content: const Text(
          'Your upload or conversion is still in progress. Cancelling will stop the job.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep waiting'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel conversion'),
          ),
        ],
      ),
    );

    if (shouldCancel == true && mounted) {
      await ref.read(conversionControllerProvider.notifier).cancel();
      if (mounted) context.go(AppRoutes.home);
    }
  }

  String _statusHeadline(ConversionState state) {
    return switch (state) {
      ConversionWakingServer() => 'Connecting to the server...',
      ConversionUploading(:final currentFileIndex, :final totalFiles) =>
        totalFiles > 1
            ? 'Uploading file $currentFileIndex of $totalFiles...'
            : 'Uploading file...',
      ConversionCreatingJob() => 'Preparing conversion...',
      ConversionQueued() => 'Waiting in queue',
      ConversionProcessing(:final isLocal) =>
        isLocal ? 'Processing on your device' : 'Converting your file',
      ConversionDone() => 'Conversion complete!',
      ConversionFailed() => 'Conversion failed',
      ConversionExpired() => 'Conversion expired',
      ConversionCancelled() => 'Conversion cancelled',
      _ => 'Starting...',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(conversionControllerProvider);

    ref.listen<ConversionState>(conversionControllerProvider, (prev, next) {
      if (!mounted) return;
      if (prev.runtimeType != next.runtimeType) {
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            _statusHeadline(next),
            Directionality.of(context),
          ),
        );
      }
      if (next is ConversionDone && !_navigatedToResult) {
        _navigatedToResult = true;
        unawaited(ref.read(wakelockServiceProvider).disable());
        final haptics = ref.read(hapticsEnabledProvider);
        unawaited(HapticsHelper.medium(enabled: haptics));
        context.go(AppRoutes.result, extra: next.job);
      } else if (next is ConversionFailed ||
          next is ConversionExpired ||
          next is ConversionCancelled) {
        unawaited(ref.read(wakelockServiceProvider).disable());
      }
    });

    if (state is ConversionDone && !_navigatedToResult) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_navigatedToResult) {
          _navigatedToResult = true;
          context.go(AppRoutes.result, extra: state.job);
        }
      });
    }

    final multiFirst = widget.multiInput?.inputs.isNotEmpty == true
        ? widget.multiInput!.inputs.first
        : null;
    final filename =
        _extractFilename(state) ??
        widget.multiInput?.displayFilename ??
        widget.input?.filename ??
        multiFirst?.filename ??
        'file';
    final source =
        _extractSource(state) ??
        widget.input?.sourceFormat ??
        multiFirst?.sourceFormat ??
        '';
    final target =
        _extractTarget(state) ??
        widget.input?.targetFormat ??
        multiFirst?.targetFormat ??
        '';
    final sizeBytes =
        _extractSize(state) ??
        widget.input?.sizeBytes ??
        widget.multiInput?.totalSizeBytes ??
        0;

    return PopScope(
      canPop: !_isActiveState(state),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmCancel());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Symbols.arrow_back),
            onPressed: _confirmCancel,
          ),
          title: const Text('Processing File'),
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
                          'Step 3 of 3',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  if (state is ConversionFailed)
                    _FailureView(
                      state: state,
                      onRetry: state.canRetry
                          ? () => ref
                                .read(conversionControllerProvider.notifier)
                                .retryLast()
                          : null,
                      onChooseFormat: () => context.pop(),
                    )
                  else if (state is ConversionExpired)
                    _ExpiredView(
                      message: state.message,
                      onBackHome: () => context.go(AppRoutes.home),
                    )
                  else if (state is ConversionCancelled)
                    _CancelledView(
                      onBackHome: () => context.go(AppRoutes.home),
                    )
                  else ...[
                    // Central Source -> Target Visual Stage
                    _ConversionStageHero(
                      source: source,
                      target: target,
                      headline: _statusHeadline(state),
                      state: state,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Active File Card
                    _ActiveFileCard(
                      filename: filename,
                      sizeBytes: sizeBytes,
                      source: source,
                      target: target,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // 3-Step Progress Tracker
                    _ThreeStepTracker(state: state),
                    const SizedBox(height: AppSpacing.lg),

                    // Info Message
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Icon(Symbols.info, size: 20, color: colors.primary),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Conversion time depends on file size and complexity.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.primaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    OutlinedButton.icon(
                      onPressed: _confirmCancel,
                      icon: const Icon(Symbols.close),
                      label: const Text('Cancel'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _extractFilename(ConversionState state) => switch (state) {
    ConversionValidating(:final filename) => filename,
    ConversionWakingServer(:final filename) => filename,
    ConversionUploading(:final filename) => filename,
    ConversionCreatingJob(:final filename) => filename,
    ConversionQueued(:final filename) => filename,
    ConversionProcessing(:final filename) => filename,
    ConversionFailed(:final filename) => filename,
    _ => null,
  };

  String? _extractSource(ConversionState state) => switch (state) {
    ConversionValidating(:final sourceFormat) => sourceFormat,
    ConversionWakingServer(:final sourceFormat) => sourceFormat,
    ConversionUploading(:final sourceFormat) => sourceFormat,
    ConversionCreatingJob(:final sourceFormat) => sourceFormat,
    ConversionQueued(:final sourceFormat) => sourceFormat,
    ConversionProcessing(:final sourceFormat) => sourceFormat,
    ConversionFailed(:final sourceFormat) => sourceFormat,
    _ => null,
  };

  String? _extractTarget(ConversionState state) => switch (state) {
    ConversionValidating(:final targetFormat) => targetFormat,
    ConversionWakingServer(:final targetFormat) => targetFormat,
    ConversionUploading(:final targetFormat) => targetFormat,
    ConversionCreatingJob(:final targetFormat) => targetFormat,
    ConversionQueued(:final targetFormat) => targetFormat,
    ConversionProcessing(:final targetFormat) => targetFormat,
    ConversionFailed(:final targetFormat) => targetFormat,
    _ => null,
  };

  int? _extractSize(ConversionState state) => switch (state) {
    ConversionUploading(:final totalBytes) => totalBytes,
    ConversionCreatingJob(:final sizeBytes) => sizeBytes,
    ConversionQueued(:final sizeBytes) => sizeBytes,
    ConversionProcessing(:final sizeBytes) => sizeBytes,
    _ => null,
  };
}

class _ConversionStageHero extends StatelessWidget {
  const _ConversionStageHero({
    required this.source,
    required this.target,
    required this.headline,
    required this.state,
  });

  final String source;
  final String target;
  final String headline;
  final ConversionState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    final uploadProgress = state is ConversionUploading
        ? (state as ConversionUploading).progress
        : null;
    final elapsed = switch (state) {
      ConversionWakingServer(:final elapsedSeconds) => elapsedSeconds,
      ConversionQueued(:final elapsedSeconds) => elapsedSeconds,
      ConversionProcessing(:final elapsedSeconds) => elapsedSeconds,
      _ => null,
    };
    final retryAfter = switch (state) {
      ConversionQueued(:final retryAfterSeconds) => retryAfterSeconds,
      ConversionProcessing(:final retryAfterSeconds) => retryAfterSeconds,
      _ => null,
    };
    final currentState = state;
    final localState =
        currentState is ConversionProcessing && currentState.isLocal
        ? currentState
        : null;
    final localProgress = localState?.progressFraction;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _FormatPill(
                  label: source.isEmpty ? 'FILE' : source.toUpperCase(),
                ),
                const SizedBox(width: AppSpacing.md),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.selectedBackground,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(
                    Symbols.arrow_forward,
                    color: colors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                _FormatPill(
                  label: target.isEmpty ? 'OUT' : target.toUpperCase(),
                  highlighted: true,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            ClipRRect(
              borderRadius: AppRadius.fullAll,
              child: LinearProgressIndicator(
                value: uploadProgress ?? localProgress,
                minHeight: 8,
                backgroundColor: colors.border,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              headline,
              style: textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            if (uploadProgress != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${(uploadProgress * 100).round()}% uploaded',
                style: AppTypography.mono(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else if (localState != null &&
                (localProgress != null || localState.totalItems > 1)) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                localState.totalItems > 1
                    ? 'Item ${localState.currentItem} of ${localState.totalItems}'
                    : '${((localProgress ?? 0) * 100).round()}%',
                style: AppTypography.mono(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else if (elapsed != null && elapsed > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Elapsed: $elapsed s',
                style: AppTypography.mono(
                  color: colors.secondaryText,
                ),
              ),
            ],
            if (state is ConversionWakingServer) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Waking up the server. This can take up to a minute.',
                style: textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            if (retryAfter != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Server is busy, retrying in ${retryAfter}s',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.warning,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (elapsed != null && elapsed >= 45) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Taking longer than usual. You can keep waiting or cancel.',
                style: textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FormatPill extends StatelessWidget {
  const _FormatPill({
    required this.label,
    this.highlighted = false,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: highlighted ? colors.selectedBackground : colors.background,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: highlighted ? colors.primary : colors.border),
      ),
      child: Text(
        label,
        style: AppTypography.mono(
          color: highlighted ? colors.primary : colors.primaryText,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ActiveFileCard extends StatelessWidget {
  const _ActiveFileCard({
    required this.filename,
    required this.sizeBytes,
    required this.source,
    required this.target,
  });

  final String filename;
  final int sizeBytes;
  final String source;
  final String target;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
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
              child: Icon(Symbols.description, color: colors.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    FileFormatUtils.truncateMiddle(filename),
                    style: AppTypography.mono(
                      color: colors.primaryText,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${FileFormatUtils.formatBytes(sizeBytes)} • ${source.toUpperCase()} → ${target.toUpperCase()}',
                    style: AppTypography.mono(
                      color: colors.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThreeStepTracker extends StatelessWidget {
  const _ThreeStepTracker({required this.state});

  final ConversionState state;

  @override
  Widget build(BuildContext context) {
    final step1Done =
        state is ConversionCreatingJob ||
        state is ConversionQueued ||
        state is ConversionProcessing ||
        state is ConversionDone;
    final step1Active =
        state is ConversionUploading ||
        state is ConversionWakingServer ||
        state is ConversionValidating;

    final step2Done = state is ConversionDone;
    final step2Active =
        state is ConversionCreatingJob ||
        state is ConversionQueued ||
        state is ConversionProcessing;

    final step3Done = state is ConversionDone;
    final currentState = state;
    final isLocal =
        currentState is ConversionProcessing && currentState.isLocal;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            if (!isLocal)
              _StepRow(
                label: 'Uploading file',
                isDone: step1Done,
                isActive: step1Active,
                showConnector: true,
              )
            else
              _StepRow(
                label: 'Validating file',
                isDone: step1Done,
                isActive: state is ConversionValidating,
                showConnector: true,
              ),
            _StepRow(
              label: isLocal
                  ? 'Processing on your device'
                  : 'Processing conversion',
              isDone: step2Done,
              isActive: step2Active,
              showConnector: true,
            ),
            _StepRow(
              label: isLocal ? 'Saving result' : 'Preparing download',
              isDone: step3Done,
              isActive: false,
              showConnector: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.isDone,
    required this.isActive,
    required this.showConnector,
  });

  final String label;
  final bool isDone;
  final bool isActive;
  final bool showConnector;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    final bgColor = isDone
        ? colors.primary
        : isActive
        ? colors.selectedBackground
        : colors.background;
    final borderColor = isDone || isActive ? colors.primary : colors.border;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor),
              ),
              child: Icon(
                isDone
                    ? Symbols.check
                    : isActive
                    ? Symbols.sync
                    : Symbols.circle,
                size: 16,
                color: isDone
                    ? colors.onPrimary
                    : isActive
                    ? colors.primary
                    : colors.secondaryText,
              ),
            ),
            if (showConnector)
              Container(
                width: 2,
                height: 24,
                color: isDone ? colors.primary : colors.border,
              ),
          ],
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: isDone || isActive
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: isDone || isActive
                          ? colors.primaryText
                          : colors.secondaryText,
                    ),
                  ),
                ),
                if (isDone) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Done',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ] else if (isActive) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'In progress',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({
    required this.state,
    required this.onRetry,
    required this.onChooseFormat,
  });

  final ConversionFailed state;
  final VoidCallback? onRetry;
  final VoidCallback onChooseFormat;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Symbols.error,
                color: colors.onErrorContainer,
                size: 28,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Conversion failed', style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.error.friendlyMessage,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              state.error.nextAction,
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (state.error case UnknownError(:final requestId)
                when requestId.isNotEmpty &&
                    requestId != 'local' &&
                    requestId != 'unknown') ...[
              const SizedBox(height: AppSpacing.sm),
              Builder(
                builder: (context) {
                  final shortRef = requestId.length > 8
                      ? requestId.substring(0, 8)
                      : requestId;
                  return TextButton.icon(
                    onPressed: () {
                      unawaited(
                        Clipboard.setData(ClipboardData(text: shortRef)),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Reference code copied.'),
                        ),
                      );
                    },
                    icon: const Icon(Symbols.content_copy, size: 16),
                    label: Text('Ref: $shortRef'),
                  );
                },
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            if (onRetry != null) ...[
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Symbols.refresh),
                label: const Text('Retry'),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            OutlinedButton(
              onPressed: onChooseFormat,
              child: const Text('Choose another format'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiredView extends StatelessWidget {
  const _ExpiredView({
    required this.message,
    required this.onBackHome,
  });

  final String message;
  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Icon(Symbols.schedule, color: colors.warning, size: 40),
            const SizedBox(height: AppSpacing.md),
            Text('Conversion expired', style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: onBackHome,
              child: const Text('Back to Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CancelledView extends StatelessWidget {
  const _CancelledView({required this.onBackHome});

  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            const Icon(Symbols.cancel, size: 40),
            const SizedBox(height: AppSpacing.md),
            Text('Conversion cancelled', style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: onBackHome,
              child: const Text('Back to Home'),
            ),
          ],
        ),
      ),
    );
  }
}
