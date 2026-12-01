import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/features/scanner/application/scan_image_processor.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

typedef PreviewRendererFn =
    Future<Uint8List> Function({
      required String proxyPath,
      required PageEdit edit,
    });

typedef LoupeImageLoaderFn = Future<ui.Image?> Function(String imagePath);

/// Immutable drag state for crop corner handles and the loupe overlay.
@immutable
class CropDragState {
  const CropDragState({
    required this.quad,
    this.activeHandleIndex,
  });

  final ScanQuad quad;
  final int? activeHandleIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CropDragState &&
          other.quad == quad &&
          other.activeHandleIndex == activeHandleIndex;

  @override
  int get hashCode => Object.hash(quad, activeHandleIndex);
}

/// Computes the clamped top-left position and [RawMagnifier.focalPointOffset]
/// for the circular crop-corner loupe so it stays inside [bounds], avoids the
/// user's finger, and centers magnification exactly on [cornerPos].
({Offset loupeTopLeft, Offset focalPointOffset}) computeCropLoupeLayout({
  required Offset cornerPos,
  required Size bounds,
  double loupeSize = 108,
}) {
  final half = loupeSize / 2;
  const verticalGap = 28;
  const horizontalGap = 16;

  final preferAbove = cornerPos.dy - (loupeSize + verticalGap) >= 0;
  final rawTop = preferAbove
      ? cornerPos.dy - loupeSize - verticalGap
      : cornerPos.dy + verticalGap;
  final rawLeft = cornerPos.dx > bounds.width * 0.5
      ? cornerPos.dx - loupeSize - horizontalGap
      : cornerPos.dx + horizontalGap;

  final maxLeft = math.max<double>(0, bounds.width - loupeSize);
  final maxTop = math.max<double>(0, bounds.height - loupeSize);
  final clampedLeft = rawLeft.clamp(0.0, maxLeft);
  final clampedTop = rawTop.clamp(0.0, maxTop);
  final loupeCenter = Offset(clampedLeft + half, clampedTop + half);

  return (
    loupeTopLeft: Offset(clampedLeft, clampedTop),
    focalPointOffset: cornerPos - loupeCenter,
  );
}

/// Screen 3 – Crop & Edit: Non-destructive corner crop, rotation, live-rendered
/// filters, and brightness/contrast controls.
class ScannerCropScreen extends ConsumerStatefulWidget {
  const ScannerCropScreen({
    required this.pageId,
    this.isNew = false,
    this.queueIndex,
    this.queueTotal,
    this.previewRenderer,
    this.loupeImageLoader,
    this.onSectionBuild,
    super.key,
  });

  final String pageId;
  final bool isNew;
  final int? queueIndex;
  final int? queueTotal;
  final PreviewRendererFn? previewRenderer;
  final LoupeImageLoaderFn? loupeImageLoader;
  @visibleForTesting
  final void Function(String section)? onSectionBuild;

  @override
  ConsumerState<ScannerCropScreen> createState() => _ScannerCropScreenState();
}

class _ScannerCropScreenState extends ConsumerState<ScannerCropScreen> {
  late PageEdit _edit;
  late PageEdit _initialEdit;
  bool _initialized = false;
  bool _isSaving = false;
  final Map<ScanFilter, Uint8List> _filterThumbs = {};
  final Set<ScanFilter> _loadingFilterThumbs = {};
  int _filterThumbEpoch = 0;

  // Two-layer preview state:
  // - _baseFilterBytes: proxy rendered with _baseFilter at (brightness=0, contrast=0)
  //   so GPU ColorFilter.matrix can update on every slider onChanged at 60fps.
  // - _livePreviewBytes: full-quality isolated render matching _bakedEdit.
  Uint8List? _baseFilterBytes;
  ScanFilter? _baseFilter;
  Uint8List? _livePreviewBytes;
  PageEdit? _bakedEdit;

  // Coalescing render loop state (at most one render in flight).
  bool _renderInFlight = false;
  PageEdit? _pendingRenderEdit;
  Timer? _qualityTimer;

  // Fine-grained drag state: only the overlay painter, 4 hit targets, and
  // the loupe listen to these notifiers so dragging never rebuilds the screen.
  late final ValueNotifier<CropDragState> _dragNotifier;
  final ValueNotifier<ui.Image?> _loupeImageNotifier = ValueNotifier(null);
  bool _loupeImageLoading = false;
  int _loupeLoadEpoch = 0;
  int? _activePointerId;
  ScanQuad? _preDragQuad;

  bool get _inQueue =>
      widget.queueIndex != null &&
      widget.queueTotal != null &&
      widget.queueTotal! > 1;

  PreviewRendererFn get _renderPreview =>
      widget.previewRenderer ?? ScanImageProcessor.renderPreviewJpeg;

  LoupeImageLoaderFn get _loadLoupeImage =>
      widget.loupeImageLoader ?? _defaultLoupeImageLoader;

  static Future<ui.Image?> _defaultLoupeImageLoader(String imagePath) async {
    final file = File(imagePath);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final page = _findPage();
    _edit = page?.edit ?? const PageEdit();
    _initialEdit = _edit;
    _dragNotifier = ValueNotifier(CropDragState(quad: _edit.corners));
    if (page != null) {
      if (_edit.filter != ScanFilter.original ||
          _edit.brightness.abs() > 0.005 ||
          _edit.contrast.abs() > 0.005) {
        _enqueueCoalescingRender(page, _edit);
      }
    }
  }

  @override
  void dispose() {
    _qualityTimer?.cancel();
    _dragNotifier.dispose();
    _disposeLoupeImage();
    _loupeImageNotifier.dispose();
    super.dispose();
  }

  void _disposeLoupeImage() {
    _loupeLoadEpoch++;
    _loupeImageLoading = false;
    final prev = _loupeImageNotifier.value;
    _loupeImageNotifier.value = null;
    prev?.dispose();
  }

  void _ensureLoupeImageLoaded(ScanPage page) {
    if (_loupeImageNotifier.value != null || _loupeImageLoading) return;
    _loupeImageLoading = true;
    final epoch = ++_loupeLoadEpoch;
    final sourcePath = File(page.originalPath).existsSync()
        ? page.originalPath
        : page.proxyPath;
    unawaited(
      _loadLoupeImage(sourcePath)
          .then((image) {
            if (!mounted || epoch != _loupeLoadEpoch) {
              image?.dispose();
              return;
            }
            _loupeImageLoading = false;
            _loupeImageNotifier.value = image;
          })
          .catchError((Object _) {
            if (epoch == _loupeLoadEpoch) {
              _loupeImageLoading = false;
            }
          }),
    );
  }

  ScanPage? _findPage() {
    final sessionState = ref.read(scannerControllerProvider);
    if (sessionState is ScannerSessionActive) {
      return sessionState.session.pageById(widget.pageId);
    }
    return null;
  }

  void _ensureFilterThumbLoaded(ScanPage page, ScanFilter filter) {
    if (_filterThumbs.containsKey(filter) ||
        _loadingFilterThumbs.contains(filter)) {
      return;
    }
    _loadingFilterThumbs.add(filter);
    final epoch = _filterThumbEpoch;
    final turns = _edit.rotationQuarterTurns;
    unawaited(
      ScanImageProcessor.renderFilterThumb(
            thumbPath: page.thumbPath,
            filter: filter,
            rotationQuarterTurns: turns,
          )
          .then((bytes) {
            if (!mounted || epoch != _filterThumbEpoch) return;
            setState(() {
              _loadingFilterThumbs.remove(filter);
              _filterThumbs[filter] = bytes;
            });
          })
          .catchError((Object _) {
            _loadingFilterThumbs.remove(filter);
          }),
    );
  }

  void _enqueueCoalescingRender(ScanPage page, PageEdit targetEdit) {
    final needsRender =
        targetEdit.filter != ScanFilter.original ||
        targetEdit.brightness.abs() > 0.005 ||
        targetEdit.contrast.abs() > 0.005;

    if (!needsRender) {
      _pendingRenderEdit = null;
      if (_livePreviewBytes != null || _baseFilterBytes != null) {
        setState(() {
          _livePreviewBytes = null;
          _bakedEdit = null;
          _baseFilterBytes = null;
          _baseFilter = null;
        });
      }
      return;
    }

    _pendingRenderEdit = targetEdit;
    if (_renderInFlight) return;
    unawaited(_runCoalescingLoop(page));
  }

  Future<void> _runCoalescingLoop(ScanPage page) async {
    _renderInFlight = true;
    try {
      while (_pendingRenderEdit != null && mounted) {
        final nextEdit = _pendingRenderEdit!;
        _pendingRenderEdit = null;
        try {
          // Ensure base filter image (without brightness/contrast) is cached
          // whenever a non-original filter is active so subsequent slider
          // drags apply ColorFilter.matrix on top of the filtered base.
          if (nextEdit.filter != ScanFilter.original &&
              _baseFilter != nextEdit.filter) {
            final baseBytes = await _renderPreview(
              proxyPath: page.proxyPath,
              edit: nextEdit.copyWith(brightness: 0, contrast: 0),
            );
            if (!mounted) return;
            _baseFilter = nextEdit.filter;
            _baseFilterBytes = baseBytes;
          }

          final Uint8List bytes;
          if (nextEdit.brightness.abs() <= 0.005 &&
              nextEdit.contrast.abs() <= 0.005 &&
              _baseFilter == nextEdit.filter &&
              _baseFilterBytes != null) {
            bytes = _baseFilterBytes!;
          } else {
            bytes = await _renderPreview(
              proxyPath: page.proxyPath,
              edit: nextEdit,
            );
          }
          if (!mounted) return;
          setState(() {
            _livePreviewBytes = bytes;
            _bakedEdit = nextEdit;
          });
        } on Object {
          // Ignore transient decode failures; existing preview stays visible.
        }
      }
    } finally {
      _renderInFlight = false;
    }
  }

  void _onAdjustmentChanged(ScanPage page, PageEdit next) {
    setState(() => _edit = next);
    _qualityTimer?.cancel();
    _qualityTimer = Timer(
      const Duration(milliseconds: 150),
      () => _enqueueCoalescingRender(page, _edit),
    );
  }

  void _onAdjustmentEnd(ScanPage page) {
    _qualityTimer?.cancel();
    _enqueueCoalescingRender(page, _edit);
  }

  void _updateEdit(ScanPage page, PageEdit next, {bool reRender = false}) {
    final invalidateThumbs =
        next.rotationQuarterTurns != _edit.rotationQuarterTurns ||
        next.corners != _edit.corners;
    setState(() {
      _edit = next;
      if (invalidateThumbs) {
        _filterThumbEpoch++;
        _filterThumbs.clear();
        _loadingFilterThumbs.clear();
      }
    });
    if (_dragNotifier.value.quad != next.corners) {
      _dragNotifier.value = CropDragState(
        quad: next.corners,
        activeHandleIndex: _dragNotifier.value.activeHandleIndex,
      );
    }
    if (reRender) {
      _qualityTimer?.cancel();
      _enqueueCoalescingRender(page, next);
    }
  }

  void _resetAll(ScanPage page) {
    final reset = PageEdit(
      corners: page.autoDetectedQuad ?? ScanQuad.defaultInset,
      isAutoCrop: page.autoDetectedQuad != null,
    );
    _updateEdit(page, reset, reRender: true);
  }

  void _onCornerPointerDown(ScanPage page, int index, PointerDownEvent event) {
    if (_activePointerId != null) return;
    _activePointerId = event.pointer;
    _preDragQuad = _dragNotifier.value.quad;
    _dragNotifier.value = CropDragState(
      quad: _dragNotifier.value.quad,
      activeHandleIndex: index,
    );
    _ensureLoupeImageLoaded(page);
  }

  void _onCornerPointerMove(int index, PointerMoveEvent event, Size boxSize) {
    if (event.pointer != _activePointerId ||
        _dragNotifier.value.activeHandleIndex != index) {
      return;
    }
    if (boxSize.width <= 0 || boxSize.height <= 0) return;
    final dx = event.delta.dx / boxSize.width;
    final dy = event.delta.dy / boxSize.height;
    final pts = _dragNotifier.value.quad.points;
    final moved = ScanPoint(
      (pts[index].x + dx).clamp(0.0, 1.0),
      (pts[index].y + dy).clamp(0.0, 1.0),
    );
    final nextPts = List<ScanPoint>.from(pts)..[index] = moved;
    final candidate = ScanQuad(
      topLeft: nextPts[0],
      topRight: nextPts[1],
      bottomRight: nextPts[2],
      bottomLeft: nextPts[3],
    );
    _dragNotifier.value = CropDragState(
      quad: candidate,
      activeHandleIndex: index,
    );
  }

  void _onCornerPointerEnd(PointerEvent event) {
    if (event.pointer != _activePointerId) return;
    _activePointerId = null;
    final currentQuad = _dragNotifier.value.quad;
    final validQuad = currentQuad.isValidConvex(minArea: 0.02)
        ? currentQuad
        : (_preDragQuad ?? _edit.corners);
    _preDragQuad = null;
    _dragNotifier.value = CropDragState(
      quad: validQuad,
    );
    _edit = _edit.copyWith(corners: validQuad, isAutoCrop: false);
    _disposeLoupeImage();
  }

  Future<void> _handleBack() async {
    if (_isSaving) return;
    if (!widget.isNew) {
      // Re-editing an existing page: keep previous edit untouched.
      context.pop(false);
      return;
    }

    final changed = _edit != _initialEdit;
    if (changed || _inQueue) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_inQueue ? 'Stop importing?' : 'Discard this page?'),
          content: Text(
            _inQueue
                ? 'Pages you already saved will stay in your scan.'
                : 'Your edits to this captured page will be discarded.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(_inQueue ? 'Stop import' : 'Discard'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    ref.read(scannerControllerProvider.notifier).discardPageById(widget.pageId);
    if (mounted) {
      context.pop(true); // true = stop gallery queue if in queue
    }
  }

  Future<void> _saveThisPage() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    await ref
        .read(scannerControllerProvider.notifier)
        .updatePageEdit(widget.pageId, _edit);
    if (mounted) {
      context.pop(false);
    }
  }

  Future<void> _applyToAllPages() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final notifier = ref.read(scannerControllerProvider.notifier);
    await notifier.updatePageEdit(widget.pageId, _edit);
    await notifier.applyAppearanceToAllPages(_edit);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Filter, rotation, and adjustments applied to all pages.',
        ),
      ),
    );
    context.pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final page = _findPage();

    if (page == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Crop & Edit')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.pop(false),
            child: const Text('Back'),
          ),
        ),
      );
    }

    final proxyFile = File(page.proxyPath);
    final bakedMatches =
        _bakedEdit != null &&
        _bakedEdit!.filter == _edit.filter &&
        (_bakedEdit!.brightness - _edit.brightness).abs() <= 0.005 &&
        (_bakedEdit!.contrast - _edit.contrast).abs() <= 0.005;

    final Uint8List? displayBytes;
    final List<double> activeMatrix;
    if (bakedMatches && _livePreviewBytes != null) {
      displayBytes = _livePreviewBytes;
      activeMatrix = ScanImageProcessor.brightnessContrastMatrix(
        brightness: 0,
        contrast: 0,
      );
    } else {
      displayBytes =
          (_edit.filter != ScanFilter.original && _baseFilter == _edit.filter)
          ? _baseFilterBytes
          : null;
      activeMatrix = ScanImageProcessor.brightnessContrastMatrix(
        brightness: _edit.brightness,
        contrast: _edit.contrast,
      );
    }

    return PopScope(
      canPop: false,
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
            icon: const Icon(Symbols.close),
            onPressed: _isSaving ? null : _handleBack,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Crop & Edit'),
              if (_inQueue)
                Text(
                  'Photo ${widget.queueIndex} of ${widget.queueTotal}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _isSaving ? null : () => _resetAll(page),
              child: const Text('Reset'),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Large Preview with 4 draggable corner handles
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.cardBackground,
                      borderRadius: AppRadius.xlAll,
                      border: Border.all(color: colors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: page.aspectRatio,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final size = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );
                            final isDark =
                                Theme.of(context).brightness == Brightness.dark;
                            final darkStrokeColor = isDark
                                ? colors.onPrimary
                                : colors.primaryText;
                            final lightStrokeColor = isDark
                                ? colors.primaryText
                                : colors.onPrimary;

                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  child:
                                      (displayBytes != null ||
                                          proxyFile.existsSync())
                                      ? ColorFiltered(
                                          key: const ValueKey(
                                            'crop_preview_color_filtered',
                                          ),
                                          colorFilter: ColorFilter.matrix(
                                            activeMatrix,
                                          ),
                                          child: RotatedBox(
                                            quarterTurns:
                                                _edit.rotationQuarterTurns,
                                            child: displayBytes != null
                                                ? Image.memory(
                                                    displayBytes,
                                                    fit: BoxFit.contain,
                                                    gaplessPlayback: true,
                                                  )
                                                : Image.file(
                                                    proxyFile,
                                                    fit: BoxFit.contain,
                                                    gaplessPlayback: true,
                                                  ),
                                          ),
                                        )
                                      : Icon(
                                          Symbols.image,
                                          size: 48,
                                          color: colors.secondaryText,
                                        ),
                                ),
                                RepaintBoundary(
                                  child: CustomPaint(
                                    painter: CropOverlayPainter(
                                      dragNotifier: _dragNotifier,
                                      lineColor: colors.primary,
                                      scrimColor: colors.cameraScrim,
                                      handleFillColor: colors.onPrimary,
                                    ),
                                  ),
                                ),
                                for (var i = 0; i < 4; i++)
                                  ValueListenableBuilder<CropDragState>(
                                    valueListenable: _dragNotifier,
                                    builder: (context, dragState, child) {
                                      final pt = dragState.quad.points[i];
                                      return Positioned(
                                        left: (pt.x * size.width) - 24,
                                        top: (pt.y * size.height) - 24,
                                        child: child!,
                                      );
                                    },
                                    child: Semantics(
                                      label: 'Crop corner ${i + 1}',
                                      child: Listener(
                                        behavior: HitTestBehavior.opaque,
                                        onPointerDown: (e) =>
                                            _onCornerPointerDown(page, i, e),
                                        onPointerMove: (e) =>
                                            _onCornerPointerMove(i, e, size),
                                        onPointerUp: _onCornerPointerEnd,
                                        onPointerCancel: _onCornerPointerEnd,
                                        child: const SizedBox(
                                          width: AppSpacing.minTouchTarget,
                                          height: AppSpacing.minTouchTarget,
                                        ),
                                      ),
                                    ),
                                  ),
                                ValueListenableBuilder<CropDragState>(
                                  valueListenable: _dragNotifier,
                                  builder: (context, dragState, _) {
                                    final activeIdx =
                                        dragState.activeHandleIndex;
                                    if (activeIdx == null) {
                                      return const SizedBox.shrink();
                                    }
                                    const loupeSize = 108.0;
                                    final pt = dragState.quad.points[activeIdx];
                                    final cornerPos = Offset(
                                      pt.x * size.width,
                                      pt.y * size.height,
                                    );
                                    final layout = computeCropLoupeLayout(
                                      cornerPos: cornerPos,
                                      bounds: size,
                                    );
                                    return Positioned(
                                      left: layout.loupeTopLeft.dx,
                                      top: layout.loupeTopLeft.dy,
                                      child: ExcludeSemantics(
                                        child: RepaintBoundary(
                                          child: SizedBox.square(
                                            key: const ValueKey(
                                              'crop_corner_loupe',
                                            ),
                                            dimension: loupeSize,
                                            child: CustomPaint(
                                              painter: CropLoupePainter(
                                                dragNotifier: _dragNotifier,
                                                imageNotifier:
                                                    _loupeImageNotifier,
                                                previewSize: size,
                                                rotationQuarterTurns:
                                                    _edit.rotationQuarterTurns,
                                                lineColor: colors.primary,
                                                backgroundColor:
                                                    colors.cardBackground,
                                                darkStrokeColor:
                                                    darkStrokeColor,
                                                lightStrokeColor:
                                                    lightStrokeColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Controls panel
              Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                decoration: BoxDecoration(
                  color: colors.cardBackground,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Crop presets + Rotate Left/Right
                    Builder(
                      builder: (context) {
                        widget.onSectionBuild?.call('toolbar');
                        return Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(
                                  0,
                                  AppSpacing.minTouchTarget,
                                ),
                              ),
                              onPressed: () => _updateEdit(
                                page,
                                _edit.copyWith(
                                  corners:
                                      page.autoDetectedQuad ??
                                      ScanQuad.defaultInset,
                                  isAutoCrop: page.autoDetectedQuad != null,
                                ),
                              ),
                              icon: const Icon(Symbols.auto_fix_high, size: 18),
                              label: const Text('Auto Crop'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(
                                  0,
                                  AppSpacing.minTouchTarget,
                                ),
                              ),
                              onPressed: () => _updateEdit(
                                page,
                                _edit.copyWith(
                                  corners: ScanQuad.fullImage,
                                  isAutoCrop: false,
                                ),
                              ),
                              icon: const Icon(Symbols.crop_free, size: 18),
                              label: const Text('Full Image'),
                            ),
                            IconButton(
                              tooltip: 'Rotate Left',
                              onPressed: () => _updateEdit(
                                page,
                                _edit.copyWith(
                                  rotationQuarterTurns:
                                      (_edit.rotationQuarterTurns + 3) % 4,
                                ),
                              ),
                              icon: const Icon(Symbols.rotate_left),
                            ),
                            IconButton(
                              tooltip: 'Rotate Right',
                              onPressed: () => _updateEdit(
                                page,
                                _edit.copyWith(
                                  rotationQuarterTurns:
                                      (_edit.rotationQuarterTurns + 1) % 4,
                                ),
                              ),
                              icon: const Icon(Symbols.rotate_right),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Filters with real preview thumbnails
                    Builder(
                      builder: (context) {
                        widget.onSectionBuild?.call('filter_row');
                        return SizedBox(
                          height: 68,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: ScanFilter.values.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: AppSpacing.sm),
                            itemBuilder: (context, index) {
                              final filter = ScanFilter.values[index];
                              final selected = _edit.filter == filter;
                              _ensureFilterThumbLoaded(page, filter);
                              final thumbBytes = _filterThumbs[filter];
                              return Semantics(
                                label: '${filter.label} filter',
                                selected: selected,
                                button: true,
                                child: InkWell(
                                  onTap: () => _updateEdit(
                                    page,
                                    _edit.copyWith(filter: filter),
                                    reRender: true,
                                  ),
                                  borderRadius: AppRadius.mdAll,
                                  child: Container(
                                    width: 88,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? colors.selectedBackground
                                          : colors.background,
                                      borderRadius: AppRadius.mdAll,
                                      border: Border.all(
                                        color: selected
                                            ? colors.primary
                                            : colors.border,
                                        width: selected ? 2 : 1,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: ClipRRect(
                                            borderRadius: AppRadius.smAll,
                                            child: thumbBytes != null
                                                ? Image.memory(
                                                    thumbBytes,
                                                    fit: BoxFit.cover,
                                                    width: double.infinity,
                                                  )
                                                : Icon(
                                                    Symbols.tune,
                                                    size: 20,
                                                    color: colors.primary,
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          filter.label,
                                          style: textTheme.labelSmall?.copyWith(
                                            color: selected
                                                ? colors.primary
                                                : colors.primaryText,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.xs),

                    // Brightness & Contrast sliders with visible values + Reset
                    Builder(
                      builder: (context) {
                        widget.onSectionBuild?.call('sliders');
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _AdjustmentSlider(
                              label: 'Brightness',
                              value: _edit.brightness,
                              onChanged: (v) => _onAdjustmentChanged(
                                page,
                                _edit.copyWith(brightness: v),
                              ),
                              onChangeEnd: (_) => _onAdjustmentEnd(page),
                            ),
                            _AdjustmentSlider(
                              label: 'Contrast',
                              value: _edit.contrast,
                              onChanged: (v) => _onAdjustmentChanged(
                                page,
                                _edit.copyWith(contrast: v),
                              ),
                              onChangeEnd: (_) => _onAdjustmentEnd(page),
                            ),
                          ],
                        );
                      },
                    ),
                    if (_edit.brightness.abs() > 0.005 ||
                        _edit.contrast.abs() > 0.005)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () {
                            _qualityTimer?.cancel();
                            _updateEdit(
                              page,
                              _edit.copyWith(brightness: 0, contrast: 0),
                              reRender: true,
                            );
                          },
                          child: const Text('Reset adjustments'),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),

                    // Bottom Actions
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSaving ? null : _applyToAllPages,
                            child: const Text('Apply to All Pages'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: FilledButton(
                            onPressed: _isSaving ? null : _saveThisPage,
                            child: const Text('Save Changes'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustmentSlider extends StatelessWidget {
  const _AdjustmentSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final pct = (value * 100).round();
    final formatted = pct > 0 ? '+$pct%' : '$pct%';
    return Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Slider(
            key: ValueKey('slider_$label'),
            value: value,
            min: -1,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            formatted,
            style: AppTypography.mono(
              color: context.appColors.secondaryText,
            ),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}

/// Paints the dimmed exterior, crop quadrilateral, and all 4 corner handles
/// in a single [CustomPainter] driven directly by [dragNotifier].
class CropOverlayPainter extends CustomPainter {
  CropOverlayPainter({
    required this.dragNotifier,
    required this.lineColor,
    required this.scrimColor,
    required this.handleFillColor,
  }) : _scrimPaint = Paint()..color = scrimColor,
       _linePaint = Paint()
         ..color = lineColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 2.5,
       _handleFillPaint = Paint()..color = handleFillColor,
       _handleStrokePaint = Paint()
         ..color = lineColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 3,
       _activeHandleStrokePaint = Paint()
         ..color = lineColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 2.5,
       super(repaint: dragNotifier);

  final ValueNotifier<CropDragState> dragNotifier;
  final Color lineColor;
  final Color scrimColor;
  final Color handleFillColor;

  final Paint _scrimPaint;
  final Paint _linePaint;
  final Paint _handleFillPaint;
  final Paint _handleStrokePaint;
  final Paint _activeHandleStrokePaint;
  final Path _scrimPath = Path()..fillType = PathFillType.evenOdd;
  final Path _quadPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final state = dragNotifier.value;
    final pts = state.quad.points;
    final offsets = [
      Offset(pts[0].x * size.width, pts[0].y * size.height),
      Offset(pts[1].x * size.width, pts[1].y * size.height),
      Offset(pts[2].x * size.width, pts[2].y * size.height),
      Offset(pts[3].x * size.width, pts[3].y * size.height),
    ];

    _quadPath
      ..reset()
      ..addPolygon(offsets, true);
    _scrimPath
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPolygon(offsets, true);

    canvas
      ..drawPath(_scrimPath, _scrimPaint)
      ..drawPath(_quadPath, _linePaint);

    for (var i = 0; i < 4; i++) {
      final isActive = state.activeHandleIndex == i;
      if (isActive) {
        // Hollow ring while dragging so pixels under the finger stay visible.
        canvas.drawCircle(offsets[i], 12, _activeHandleStrokePaint);
      } else {
        canvas
          ..drawCircle(offsets[i], 9, _handleFillPaint)
          ..drawCircle(offsets[i], 9, _handleStrokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CropOverlayPainter oldDelegate) =>
      oldDelegate.dragNotifier != dragNotifier ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.scrimColor != scrimColor ||
      oldDelegate.handleFillColor != handleFillColor;
}

/// Paints the magnified corner region from a pre-decoded [ui.Image] with an
/// open-center reticle (12 dp clear gap) and semi-transparent outgoing edges.
class CropLoupePainter extends CustomPainter {
  CropLoupePainter({
    required this.dragNotifier,
    required this.imageNotifier,
    required this.previewSize,
    required this.rotationQuarterTurns,
    required this.lineColor,
    required this.backgroundColor,
    required this.darkStrokeColor,
    required this.lightStrokeColor,
    this.magnificationScale = 2.8,
  }) : _bgPaint = Paint()..color = backgroundColor,
       _imagePaint = Paint()..filterQuality = FilterQuality.low,
       _edgePaint = Paint()
         ..color = lineColor.withValues(alpha: 0.55)
         ..style = PaintingStyle.stroke
         ..strokeWidth = 1.25,
       _darkReticlePaint = Paint()
         ..color = darkStrokeColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 2.5
         ..strokeCap = StrokeCap.round,
       _lightReticlePaint = Paint()
         ..color = lightStrokeColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 1.25
         ..strokeCap = StrokeCap.round,
       _borderPaint = Paint()
         ..color = lineColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = 2.0,
       super(repaint: Listenable.merge([dragNotifier, imageNotifier]));

  static const double reticleGapRadius = 12;
  static const double reticleTickLength = 8;

  final ValueNotifier<CropDragState> dragNotifier;
  final ValueNotifier<ui.Image?> imageNotifier;
  final Size previewSize;
  final int rotationQuarterTurns;
  final Color lineColor;
  final Color backgroundColor;
  final Color darkStrokeColor;
  final Color lightStrokeColor;
  final double magnificationScale;

  final Paint _bgPaint;
  final Paint _imagePaint;
  final Paint _edgePaint;
  final Paint _darkReticlePaint;
  final Paint _lightReticlePaint;
  final Paint _borderPaint;
  final Path _clipPath = Path();
  Size? _lastClipSize;

  @override
  void paint(Canvas canvas, Size size) {
    final state = dragNotifier.value;
    final activeIdx = state.activeHandleIndex;
    if (activeIdx == null) return;

    final half = size.width / 2;
    final center = Offset(half, half);

    if (_lastClipSize != size) {
      _lastClipSize = size;
      _clipPath
        ..reset()
        ..addOval(Offset.zero & size);
    }

    canvas
      ..save()
      ..clipPath(_clipPath)
      ..drawRect(Offset.zero & size, _bgPaint);

    final pts = state.quad.points;
    final activePt = pts[activeIdx];
    final image = imageNotifier.value;
    if (image != null &&
        previewSize.width > 0 &&
        previewSize.height > 0 &&
        image.width > 0 &&
        image.height > 0) {
      final turns = rotationQuarterTurns % 4;
      final (ix, iy) = switch (turns) {
        1 => (activePt.y, 1.0 - activePt.x),
        2 => (1.0 - activePt.x, 1.0 - activePt.y),
        3 => (1.0 - activePt.y, activePt.x),
        _ => (activePt.x, activePt.y),
      };

      final rotatedPreviewW = turns.isOdd
          ? previewSize.height
          : previewSize.width;
      final rotatedPreviewH = turns.isOdd
          ? previewSize.width
          : previewSize.height;
      final srcW =
          (size.width / rotatedPreviewW) * image.width / magnificationScale;
      final srcH =
          (size.height / rotatedPreviewH) * image.height / magnificationScale;
      final srcRect = Rect.fromCenter(
        center: Offset(ix * image.width, iy * image.height),
        width: srcW,
        height: srcH,
      );

      canvas
        ..save()
        ..translate(half, half)
        ..rotate(turns * math.pi / 2)
        ..translate(-half, -half)
        ..drawImageRect(image, srcRect, Offset.zero & size, _imagePaint)
        ..restore();
    }

    // Draw outgoing crop edges starting outside the clear center gap.
    final activePx = Offset(
      activePt.x * previewSize.width,
      activePt.y * previewSize.height,
    );
    for (final neighborIdx in [(activeIdx + 3) % 4, (activeIdx + 1) % 4]) {
      final nPt = pts[neighborIdx];
      final nPx = Offset(
        nPt.x * previewSize.width,
        nPt.y * previewSize.height,
      );
      final delta = nPx - activePx;
      final dist = delta.distance;
      if (dist > 0.001) {
        final dir = delta / dist;
        final start = center + dir * reticleGapRadius;
        final end = center + dir * half;
        canvas.drawLine(start, end, _edgePaint);
      }
    }

    // Open-center reticle: 4 short tick marks with 12 dp clear gap at center.
    const inner = reticleGapRadius;
    const outer = reticleGapRadius + reticleTickLength;
    final ticks = [
      (
        Offset(center.dx - outer, center.dy),
        Offset(center.dx - inner, center.dy),
      ),
      (
        Offset(center.dx + inner, center.dy),
        Offset(center.dx + outer, center.dy),
      ),
      (
        Offset(center.dx, center.dy - outer),
        Offset(center.dx, center.dy - inner),
      ),
      (
        Offset(center.dx, center.dy + inner),
        Offset(center.dx, center.dy + outer),
      ),
    ];
    for (final (p1, p2) in ticks) {
      canvas
        ..drawLine(p1, p2, _darkReticlePaint)
        ..drawLine(p1, p2, _lightReticlePaint);
    }

    canvas
      ..restore()
      ..drawCircle(center, half - 1, _borderPaint);
  }

  @override
  bool shouldRepaint(covariant CropLoupePainter oldDelegate) =>
      oldDelegate.dragNotifier != dragNotifier ||
      oldDelegate.imageNotifier != imageNotifier ||
      oldDelegate.previewSize != previewSize ||
      oldDelegate.rotationQuarterTurns != rotationQuarterTurns ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.darkStrokeColor != darkStrokeColor ||
      oldDelegate.lightStrokeColor != lightStrokeColor ||
      oldDelegate.magnificationScale != magnificationScale;
}
