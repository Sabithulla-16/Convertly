import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

enum ScannerCameraStatus {
  initializing,
  ready,
  permissionDenied,
  permissionPermanentlyDenied,
  unavailable,
}

/// Testable abstraction over [CameraController] for capture, flash, and preview.
abstract interface class ScannerCameraAdapter {
  bool get isInitialized;
  Future<void> initialize();
  Future<void> setFlashMode(FlashMode mode);
  Future<String> takePicture();
  Widget buildPreview();
  Future<void> dispose();
}

class _PluginCameraAdapter implements ScannerCameraAdapter {
  _PluginCameraAdapter(this._controller);

  final CameraController _controller;

  @override
  bool get isInitialized => _controller.value.isInitialized;

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> setFlashMode(FlashMode mode) => _controller.setFlashMode(mode);

  @override
  Future<String> takePicture() async {
    final file = await _controller.takePicture();
    return file.path;
  }

  @override
  Widget buildPreview() => CameraPreview(_controller);

  @override
  Future<void> dispose() => _controller.dispose();
}

/// Screen 1 – Scanner Camera: Plain camera preview (no live detection box),
/// tap-to-capture -> Crop & Edit, page strip below capture button, and flash.
class ScannerCameraScreen extends ConsumerStatefulWidget {
  const ScannerCameraScreen({
    this.retakePageId,
    this.debugInitialStatus,
    this.cameraAdapterFactory,
    this.onNavigateToCrop,
    super.key,
  });

  final String? retakePageId;
  final ScannerCameraStatus? debugInitialStatus;
  final Future<ScannerCameraAdapter> Function()? cameraAdapterFactory;
  final Future<void> Function(String pageId, {bool isNew})? onNavigateToCrop;

  @override
  ConsumerState<ScannerCameraScreen> createState() =>
      _ScannerCameraScreenState();
}

class _ScannerCameraScreenState extends ConsumerState<ScannerCameraScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _settingsChannel = MethodChannel(
    'com.convertly.convertly_mobile/file_saver',
  );

  ScannerCameraAdapter? _cameraAdapter;
  ScannerCameraStatus _status = ScannerCameraStatus.initializing;
  FlashMode _flashMode = FlashMode.auto;
  bool _flashSupported = true;
  bool _isCapturing = false;
  String? _bannerError;
  int _lastPageCount = 0;

  final ScrollController _stripScrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.debugInitialStatus != null) {
      _status = widget.debugInitialStatus!;
      if (widget.cameraAdapterFactory != null &&
          _status == ScannerCameraStatus.ready) {
        unawaited(_initCamera());
      }
    } else {
      unawaited(_initCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stripScrollController.dispose();
    unawaited(_disposeCamera());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.debugInitialStatus != null &&
        widget.cameraAdapterFactory == null) {
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_disposeCamera());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_initCamera());
    }
  }

  Future<void> _disposeCamera() async {
    final adapter = _cameraAdapter;
    _cameraAdapter = null;
    if (adapter == null) return;
    try {
      await adapter.dispose();
    } on Object {
      // Ignore camera dispose errors during teardown.
    }
  }

  Future<void> _initCamera() async {
    if (!mounted) return;
    setState(() {
      _status = ScannerCameraStatus.initializing;
      _bannerError = null;
    });

    try {
      final ScannerCameraAdapter adapter;
      if (widget.cameraAdapterFactory != null) {
        adapter = await widget.cameraAdapterFactory!();
      } else {
        final cameras = await availableCameras();
        if (cameras.isEmpty) {
          if (mounted) {
            setState(() => _status = ScannerCameraStatus.unavailable);
          }
          return;
        }
        final back = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        );
        adapter = _PluginCameraAdapter(
          CameraController(
            back,
            ResolutionPreset.veryHigh,
            enableAudio: false,
          ),
        );
      }

      await adapter.initialize();
      try {
        await adapter.setFlashMode(_flashMode);
      } on Object {
        _flashSupported = false;
      }

      if (!mounted) {
        await adapter.dispose();
        return;
      }

      _cameraAdapter = adapter;
      setState(() => _status = ScannerCameraStatus.ready);
    } on CameraException catch (e) {
      if (!mounted) return;
      final code = e.code.toLowerCase();
      if (code.contains('accessdeniedwithoutprompt') ||
          code.contains('permanently')) {
        setState(
          () => _status = ScannerCameraStatus.permissionPermanentlyDenied,
        );
      } else if (code.contains('accessdenied') || code.contains('permission')) {
        setState(() => _status = ScannerCameraStatus.permissionDenied);
      } else {
        setState(() => _status = ScannerCameraStatus.unavailable);
      }
    } on Object {
      if (mounted) {
        setState(() => _status = ScannerCameraStatus.unavailable);
      }
    }
  }

  Future<void> _capturePhoto() async {
    final adapter = _cameraAdapter;
    if (adapter == null || !adapter.isInitialized || _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
      _bannerError = null;
    });

    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.medium(enabled: haptics));

    try {
      if (_flashSupported) {
        try {
          await adapter.setFlashMode(_flashMode);
        } on Object {
          // Ignore if flash mode not supported on this lens.
        }
      }

      final capturedPath = await adapter.takePicture().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;

      final notifier = ref.read(scannerControllerProvider.notifier);
      if (widget.retakePageId != null) {
        final ok = await notifier.replacePageFromFile(
          pageId: widget.retakePageId!,
          sourcePath: capturedPath,
        );
        if (ok && mounted) {
          context.pop();
        } else if (mounted) {
          setState(() {
            _bannerError = 'Could not process captured photo. Tap Retry.';
          });
        }
        return;
      }

      final page = await notifier.addPageFromFile(capturedPath);
      if (!mounted) return;
      if (page == null) {
        final current = ref.read(scannerControllerProvider);
        final msg =
            current is ScannerSessionActive && current.limitWarning != null
            ? current.limitWarning!
            : 'Could not process captured photo. Please try again.';
        setState(() => _bannerError = msg);
        return;
      }

      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Page captured.',
          Directionality.of(context),
        ),
      );
      await _openCrop(page.id, isNew: true);
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _bannerError = 'Camera took too long to capture. Please retry.';
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _bannerError = 'Could not capture photo. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _openCrop(String pageId, {bool isNew = false}) async {
    if (widget.onNavigateToCrop != null) {
      await widget.onNavigateToCrop!(pageId, isNew: isNew);
      return;
    }
    final query = isNew ? '?isNew=1' : '';
    await context.push('${AppRoutes.scannerCrop}/$pageId$query');
  }

  Future<void> _importFromGallery() async {
    if (_isCapturing) return;
    setState(() {
      _isCapturing = true;
      _bannerError = null;
    });

    try {
      final picked = await _imagePicker.pickMultiImage();
      if (picked.isEmpty || !mounted) return;
      final notifier = ref.read(scannerControllerProvider.notifier);
      final current = ref.read(scannerControllerProvider);
      final existingCount = current is ScannerSessionActive
          ? current.session.pageCount
          : 0;
      final remaining = (ScanLimits.maxPages - existingCount).clamp(
        0,
        ScanLimits.maxPages,
      );

      if (remaining == 0) {
        setState(() {
          _bannerError =
              'You can scan up to ${ScanLimits.maxPages} pages per document.';
        });
        return;
      }

      final toImport = picked.take(remaining).toList();
      final skippedCount = picked.length - toImport.length;

      if (widget.retakePageId != null) {
        final ok = await notifier.replacePageFromFile(
          pageId: widget.retakePageId!,
          sourcePath: toImport.first.path,
        );
        if (ok && mounted) {
          context.pop();
        }
        return;
      }

      if (skippedCount > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${toImport.length} photos ($skippedCount skipped due to the 30-page limit).',
            ),
          ),
        );
      }

      final total = toImport.length;
      for (var i = 0; i < total; i++) {
        if (!mounted) return;
        final page = await notifier.addPageFromFile(toImport[i].path);
        if (!mounted) return;
        if (page == null) {
          // Corrupt/unsupported image: skip to next with friendly message.
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Skipped an unreadable image.'),
            ),
          );
          continue;
        }
        final stopQueue = await context.push<bool>(
          '${AppRoutes.scannerCrop}/${page.id}?isNew=1&queueIndex=${i + 1}&queueTotal=$total',
        );
        if (stopQueue == true) {
          break;
        }
      }
    } on Object {
      if (mounted) {
        setState(() {
          _bannerError = 'Could not import selected photos.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _cycleFlash() async {
    final next = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };
    setState(() => _flashMode = next);
    try {
      await _cameraAdapter?.setFlashMode(next);
    } on Object {
      // Ignore if flash unsupported.
    }
  }

  Future<void> _openAppSettings() async {
    if (!kIsWeb && Platform.isAndroid) {
      await _settingsChannel.invokeMethod<void>('openAppSettings');
    } else if (!kIsWeb && Platform.isIOS) {
      await launchUrl(Uri.parse('app-settings:'));
    }
  }

  Future<void> _handleBack() async {
    final sessionState = ref.read(scannerControllerProvider);
    if (sessionState is ScannerSessionActive &&
        sessionState.session.pages.isNotEmpty &&
        widget.retakePageId == null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard scanned pages?'),
          content: Text(
            'You have ${sessionState.session.pageCount} unsaved '
            '${sessionState.session.pageCount == 1 ? 'page' : 'pages'}. '
            'Leaving now will discard them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep scanning'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
      await ref.read(scannerControllerProvider.notifier).discardSession();
    }
    if (mounted) context.pop();
  }

  void _autoScrollStripIfNeeded(int pageCount) {
    if (pageCount > _lastPageCount && _stripScrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_stripScrollController.hasClients) {
          unawaited(
            _stripScrollController.animateTo(
              _stripScrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            ),
          );
        }
      });
    }
    _lastPageCount = pageCount;
  }

  IconData get _flashIcon => switch (_flashMode) {
    FlashMode.always => Symbols.flash_on,
    FlashMode.off => Symbols.flash_off,
    _ => Symbols.flash_auto,
  };

  String get _flashLabel => switch (_flashMode) {
    FlashMode.always => 'Flash On',
    FlashMode.off => 'Flash Off',
    _ => 'Flash Auto',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final sessionState = ref.watch(scannerControllerProvider);

    final pages = sessionState is ScannerSessionActive
        ? sessionState.session.pages
        : const <ScanPage>[];
    final isProcessing =
        _isCapturing ||
        (sessionState is ScannerSessionActive && sessionState.isProcessingPage);

    _autoScrollStripIfNeeded(pages.length);

    return PopScope(
      canPop: pages.isEmpty || widget.retakePageId != null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_handleBack());
        }
      },
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Symbols.arrow_back),
            onPressed: _handleBack,
          ),
          title: Text(
            widget.retakePageId != null ? 'Retake Page' : 'Document Scanner',
          ),
          actions: [
            if (_flashSupported && _status == ScannerCameraStatus.ready)
              IconButton(
                tooltip: _flashLabel,
                icon: Icon(_flashIcon),
                onPressed: _cycleFlash,
              ),
            IconButton(
              tooltip: 'Import from gallery',
              icon: const Icon(Symbols.photo_library),
              onPressed: _importFromGallery,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_bannerError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    0,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Symbols.warning,
                          size: 18,
                          color: colors.onErrorContainer,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _bannerError!,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _status == ScannerCameraStatus.ready
                              ? _capturePhoto
                              : _initCamera,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),

              // Plain Camera Preview (no live detection box, no scrim)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: ClipRRect(
                    borderRadius: AppRadius.xlAll,
                    child: _buildPreviewContent(colors, textTheme),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Text(
                  isProcessing
                      ? 'Processing photo...'
                      : 'Tap capture to scan a page',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.secondaryText,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

              // Bottom Controls: fixed Stack so capture button stays centered
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: SizedBox(
                  height: 76,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Semantics(
                            button: true,
                            label: 'Import from gallery',
                            child: IconButton(
                              onPressed: isProcessing
                                  ? null
                                  : _importFromGallery,
                              icon: const Icon(Symbols.photo_library),
                              tooltip: 'Gallery',
                            ),
                          ),
                          if (pages.isNotEmpty && widget.retakePageId == null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${pages.length} of ${ScanLimits.maxPages}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.secondaryText,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(
                                      0,
                                      AppSpacing.minTouchTarget,
                                    ),
                                  ),
                                  onPressed: isProcessing
                                      ? null
                                      : () => context.push(
                                          AppRoutes.scannerReview,
                                        ),
                                  child: const Text('Review'),
                                ),
                              ],
                            )
                          else
                            const SizedBox(
                              width: AppSpacing.minTouchTarget,
                            ),
                        ],
                      ),
                      // Center: Capture Button (mathematically centered)
                      Align(
                        child: Semantics(
                          button: true,
                          label: 'Capture page',
                          child: InkWell(
                            key: const ValueKey('scanner_capture_button'),
                            onTap:
                                _status == ScannerCameraStatus.ready &&
                                    !isProcessing
                                ? _capturePhoto
                                : null,
                            customBorder: const CircleBorder(),
                            child: Container(
                              width: 72,
                              height: 72,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.primary,
                                  width: 3,
                                ),
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _status == ScannerCameraStatus.ready
                                      ? colors.primary
                                      : colors.border,
                                ),
                                child: isProcessing
                                    ? Padding(
                                        padding: const EdgeInsets.all(18),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: colors.onPrimary,
                                        ),
                                      )
                                    : Icon(
                                        Symbols.photo_camera,
                                        color: colors.onPrimary,
                                        size: 28,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Page Strip below the capture button
              if (pages.isNotEmpty && widget.retakePageId == null)
                SizedBox(
                  height: 88,
                  child: ListView.separated(
                    controller: _stripScrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    itemCount: pages.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final page = pages[index];
                      return _CameraPageThumb(
                        key: ValueKey(
                          'cam_thumb_${page.id}_r${page.editRevision}',
                        ),
                        page: page,
                        pageNumber: index + 1,
                        onTap: () => _openCrop(page.id),
                        onRemove: () {
                          ref
                              .read(scannerControllerProvider.notifier)
                              .removePageAt(index);
                          unawaited(
                            SemanticsService.sendAnnouncement(
                              View.of(context),
                              'Removed page ${index + 1}',
                              Directionality.of(context),
                            ),
                          );
                        },
                      );
                    },
                  ),
                )
              else
                const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewContent(AppColors colors, TextTheme textTheme) {
    switch (_status) {
      case ScannerCameraStatus.initializing:
        return ColoredBox(
          color: colors.cardBackground,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: colors.primary),
                const SizedBox(height: AppSpacing.md),
                Text('Starting camera...', style: textTheme.bodyMedium),
              ],
            ),
          ),
        );

      case ScannerCameraStatus.ready:
        final adapter = _cameraAdapter;
        if (adapter != null && adapter.isInitialized) {
          return adapter.buildPreview();
        }
        return ColoredBox(color: colors.cardBackground);

      case ScannerCameraStatus.permissionDenied:
        return _StateMessageCard(
          icon: Symbols.no_photography,
          title: 'Camera permission needed',
          message:
              'Convertly uses the camera only to scan documents on your device.',
          primaryLabel: 'Grant Permission',
          onPrimary: _initCamera,
          secondaryLabel: 'Import from Gallery',
          onSecondary: _importFromGallery,
        );

      case ScannerCameraStatus.permissionPermanentlyDenied:
        return _StateMessageCard(
          icon: Symbols.settings,
          title: 'Camera access is disabled',
          message:
              'Enable camera access in device settings, or import document photos from your gallery.',
          primaryLabel: 'Open Settings',
          onPrimary: _openAppSettings,
          secondaryLabel: 'Import from Gallery',
          onSecondary: _importFromGallery,
        );

      case ScannerCameraStatus.unavailable:
        return _StateMessageCard(
          icon: Symbols.videocam_off,
          title: 'Camera unavailable',
          message:
              'No working camera was found on this device. You can still scan photos from your gallery.',
          primaryLabel: 'Import from Gallery',
          onPrimary: _importFromGallery,
        );
    }
  }
}

class _CameraPageThumb extends StatelessWidget {
  const _CameraPageThumb({
    required this.page,
    required this.pageNumber,
    required this.onTap,
    required this.onRemove,
    super.key,
  });

  final ScanPage page;
  final int pageNumber;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final thumbFile = File(page.thumbPath);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          button: true,
          label: 'Edit page $pageNumber',
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.mdAll,
            child: Container(
              width: 56,
              height: 72,
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.mdAll,
                border: Border.all(color: colors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: thumbFile.existsSync()
                  ? RotatedBox(
                      quarterTurns: page.editRevision > 0
                          ? 0
                          : page.edit.rotationQuarterTurns,
                      child: Image.file(
                        thumbFile,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    )
                  : Icon(Symbols.description, color: colors.secondaryText),
            ),
          ),
        ),
        Positioned(
          top: -12,
          right: -12,
          child: Semantics(
            button: true,
            label: 'Remove page $pageNumber',
            child: SizedBox(
              width: AppSpacing.minTouchTarget,
              height: AppSpacing.minTouchTarget,
              child: InkWell(
                onTap: onRemove,
                customBorder: const CircleBorder(),
                child: Center(
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: colors.error,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Symbols.close,
                      size: 13,
                      color: colors.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StateMessageCard extends StatelessWidget {
  const _StateMessageCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      color: colors.cardBackground,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: colors.primary),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.secondaryText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: onPrimary,
                child: Text(primaryLabel),
              ),
              if (secondaryLabel != null && onSecondary != null) ...[
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  onPressed: onSecondary,
                  child: Text(secondaryLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
