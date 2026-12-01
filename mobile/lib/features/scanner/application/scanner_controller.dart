import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/file_saver.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_ops_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/features/scanner/application/edge_detector.dart';
import 'package:convertly_mobile/features/scanner/application/scan_image_processor.dart';
import 'package:convertly_mobile/features/scanner/data/scan_session_storage.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_record.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// Manages the active Document Scanner session, page edits, and export.
class ScannerController extends StateNotifier<ScannerSessionState> {
  ScannerController({
    required ScanSessionStorage storage,
    required EdgeDetector edgeDetector,
    required FileSaver fileSaver,
    required SharedPreferences prefs,
    void Function(ScanRecord record, String? sourceThumbPath)? onRecordSaved,
    Future<int?> Function(ExportOptions options, ScanSession session)?
    estimateRunner,
  }) : _storage = storage,
       _edgeDetector = edgeDetector,
       _fileSaver = fileSaver,
       _prefs = prefs,
       _onRecordSaved = onRecordSaved,
       _estimateRunner = estimateRunner,
       super(const ScannerSessionIdle());

  final ScanSessionStorage _storage;
  final EdgeDetector _edgeDetector;
  final FileSaver _fileSaver;
  // ignore: unused_field, reserved for scanner settings if needed later
  final SharedPreferences _prefs;
  final void Function(ScanRecord record, String? sourceThumbPath)?
  _onRecordSaved;
  final Future<int?> Function(ExportOptions options, ScanSession session)?
  _estimateRunner;

  ScanExportState _exportState = const ScanExportIdle();
  ScanExportState get exportState => _exportState;

  final StreamController<ScanExportState> _exportController =
      StreamController<ScanExportState>.broadcast();
  Stream<ScanExportState> get exportStream => _exportController.stream;

  bool _exportCancelled = false;

  /// Starts a new scan session (or keeps the active one if already started).
  Future<ScanSession> ensureSession() async {
    final current = state;
    if (current is ScannerSessionActive) {
      return current.session;
    }
    final sessionId = DateTime.now().microsecondsSinceEpoch.toString();
    final dir = await _storage.createSessionDir(sessionId);
    final session = ScanSession(sessionId: sessionId, tempDirPath: dir.path);
    state = ScannerSessionActive(session: session);
    return session;
  }

  /// Adds a captured or imported image file to the session.
  /// Returns the created [ScanPage], or `null` on limit/failure.
  Future<ScanPage?> addPageFromFile(String sourcePath) async {
    final session = await ensureSession();
    if (session.isFull) {
      state = ScannerSessionActive(
        session: session,
        selectedPageIndex: session.pages.length - 1,
        limitWarning:
            'You can scan up to ${session.maxPages} pages per document.',
      );
      return null;
    }

    state = ScannerSessionActive(
      session: session,
      selectedPageIndex: session.pages.isEmpty ? 0 : session.pages.length - 1,
      isProcessingPage: true,
    );

    try {
      final pageId = 'p_${DateTime.now().microsecondsSinceEpoch}';
      final ingested = await _storage
          .ingestImage(
            sourcePath: sourcePath,
            sessionDirPath: session.tempDirPath,
            pageId: pageId,
          )
          .timeout(const Duration(seconds: 12));
      final detected = await _edgeDetector.detectFromFile(ingested.proxyPath);
      final page = ScanPage(
        id: pageId,
        originalPath: ingested.originalPath,
        proxyPath: ingested.proxyPath,
        thumbPath: ingested.thumbPath,
        width: ingested.width,
        height: ingested.height,
        autoDetectedQuad: detected,
        edit: PageEdit(
          corners: detected,
        ),
      );

      final updatedSession = session.copyWith(
        pages: [...session.pages, page],
      );
      state = ScannerSessionActive(
        session: updatedSession,
        selectedPageIndex: updatedSession.pages.length - 1,
      );
      return page;
    } on AppError catch (e) {
      state = ScannerSessionActive(
        session: session,
        selectedPageIndex: session.pages.isEmpty ? 0 : session.pages.length - 1,
        limitWarning: '${e.friendlyMessage} ${e.nextAction}',
      );
      return null;
    } on TimeoutException {
      state = ScannerSessionActive(
        session: session,
        selectedPageIndex: session.pages.isEmpty ? 0 : session.pages.length - 1,
        limitWarning: 'Processing took too long. Please try again.',
      );
      return null;
    } on Object {
      state = ScannerSessionActive(
        session: session,
        selectedPageIndex: session.pages.isEmpty ? 0 : session.pages.length - 1,
        limitWarning: 'Could not read that image. Try another photo.',
      );
      return null;
    }
  }

  /// Replaces an existing page in-place (for Retake on Screen 2).
  Future<bool> replacePageFromFile({
    required String pageId,
    required String sourcePath,
  }) async {
    final current = state;
    if (current is! ScannerSessionActive) {
      return (await addPageFromFile(sourcePath)) != null;
    }
    final session = current.session;
    final idx = session.pages.indexWhere((p) => p.id == pageId);
    if (idx < 0) return (await addPageFromFile(sourcePath)) != null;

    state = ScannerSessionActive(
      session: session,
      selectedPageIndex: idx,
      isProcessingPage: true,
    );

    try {
      final newPageId = 'p_${DateTime.now().microsecondsSinceEpoch}';
      final ingested = await _storage.ingestImage(
        sourcePath: sourcePath,
        sessionDirPath: session.tempDirPath,
        pageId: newPageId,
      );
      final detected = await _edgeDetector.detectFromFile(ingested.proxyPath);
      final replacement = ScanPage(
        id: newPageId,
        originalPath: ingested.originalPath,
        proxyPath: ingested.proxyPath,
        thumbPath: ingested.thumbPath,
        width: ingested.width,
        height: ingested.height,
        autoDetectedQuad: detected,
        edit: PageEdit(
          corners: detected,
        ),
      );

      final updatedPages = List<ScanPage>.from(session.pages);
      updatedPages[idx] = replacement;
      state = ScannerSessionActive(
        session: session.copyWith(pages: updatedPages),
        selectedPageIndex: idx,
      );
      return true;
    } on Object {
      state = ScannerSessionActive(
        session: session,
        selectedPageIndex: idx,
        limitWarning: 'Could not capture replacement page. Try again.',
      );
      return false;
    }
  }

  void selectPage(int index) {
    final current = state;
    if (current is! ScannerSessionActive || current.session.isEmpty) return;
    state = ScannerSessionActive(
      session: current.session,
      selectedPageIndex: index.clamp(0, current.session.pages.length - 1),
    );
  }

  void reorderPage(int oldIndex, int newIndex) {
    final current = state;
    if (current is! ScannerSessionActive) return;
    final pages = List<ScanPage>.from(current.session.pages);
    if (oldIndex < 0 || oldIndex >= pages.length) return;
    var target = newIndex;
    if (oldIndex < target) target -= 1;
    target = target.clamp(0, pages.length - 1);
    final moved = pages.removeAt(oldIndex);
    pages.insert(target, moved);
    state = ScannerSessionActive(
      session: current.session.copyWith(pages: pages),
      selectedPageIndex: target,
    );
  }

  void removePageAt(int index) {
    final current = state;
    if (current is! ScannerSessionActive) return;
    final pages = List<ScanPage>.from(current.session.pages);
    if (index < 0 || index >= pages.length) return;
    final removed = pages.removeAt(index);
    unawaited(_deletePageFiles(removed));
    final nextSelected = pages.isEmpty
        ? 0
        : index.clamp(0, pages.length - 1);
    state = ScannerSessionActive(
      session: current.session.copyWith(pages: pages),
      selectedPageIndex: nextSelected,
    );
  }

  /// Removes a page by [pageId] and deletes its temp files (e.g. when
  /// cancelling Crop & Edit on a freshly captured page).
  void discardPageById(String pageId) {
    final current = state;
    if (current is! ScannerSessionActive) return;
    final idx = current.session.pages.indexWhere((p) => p.id == pageId);
    if (idx >= 0) {
      removePageAt(idx);
    }
  }

  Future<void> _deletePageFiles(ScanPage page) async {
    for (final path in [
      page.originalPath,
      page.proxyPath,
      page.thumbPath,
      if (page.editedPreviewPath != null) page.editedPreviewPath!,
    ]) {
      _evictFromImageCache(path);
      try {
        final f = File(path);
        if (f.existsSync()) await f.delete();
      } on Object {
        // Best-effort temp cleanup.
      }
    }
  }

  void _evictFromImageCache(String path) {
    try {
      PaintingBinding.instance.imageCache.evict(FileImage(File(path)));
    } on Object {
      // Safe no-op when binding is not initialized in pure unit tests.
    }
  }

  bool _cancelApplyAll = false;

  void cancelApplyAll() {
    _cancelApplyAll = true;
  }

  Future<void> updatePageEdit(String pageId, PageEdit edit) async {
    final current = state;
    if (current is! ScannerSessionActive) return;
    final oldPage = current.session.pageById(pageId);
    if (oldPage == null) return;

    final nextRev = oldPage.editRevision + 1;
    final sep = Platform.pathSeparator;
    final dir = current.session.tempDirPath;
    final newPreviewPath = '$dir$sep${pageId}_preview_r$nextRev.jpg';
    final newThumbPath = '$dir$sep${pageId}_thumb_r$nextRev.jpg';

    await ScanImageProcessor.regeneratePreviewAndThumbnail(
      originalPath: oldPage.originalPath,
      proxyPath: oldPage.proxyPath,
      newPreviewPath: newPreviewPath,
      newThumbPath: newThumbPath,
      edit: edit,
    );

    final latest = state;
    if (latest is! ScannerSessionActive) return;
    final pages = latest.session.pages.map((p) {
      if (p.id == pageId) {
        return p.copyWith(
          edit: edit,
          editRevision: nextRev,
          editedPreviewPath: newPreviewPath,
          thumbPath: newThumbPath,
        );
      }
      return p;
    }).toList();

    state = ScannerSessionActive(
      session: latest.session.copyWith(pages: pages),
      selectedPageIndex: latest.selectedPageIndex,
    );

    _evictFromImageCache(oldPage.thumbPath);
    if (oldPage.editedPreviewPath != null &&
        oldPage.editedPreviewPath != oldPage.proxyPath) {
      _evictFromImageCache(oldPage.editedPreviewPath!);
    }
  }

  /// Applies filter, brightness, contrast, and rotation (NOT corners) from [sourceEdit]
  /// to every page in the session and regenerates their previews & thumbnails
  /// in order (cancellable).
  Future<void> applyAppearanceToAllPages(PageEdit sourceEdit) async {
    final current = state;
    if (current is! ScannerSessionActive) return;
    _cancelApplyAll = false;
    final sep = Platform.pathSeparator;
    final dir = current.session.tempDirPath;
    final snapshot = List<ScanPage>.from(current.session.pages);

    for (final oldPage in snapshot) {
      if (_cancelApplyAll) break;
      final nextEdit = oldPage.edit.applyAppearanceFrom(sourceEdit);
      final nextRev = oldPage.editRevision + 1;
      final newPreviewPath = '$dir$sep${oldPage.id}_preview_r$nextRev.jpg';
      final newThumbPath = '$dir$sep${oldPage.id}_thumb_r$nextRev.jpg';

      await ScanImageProcessor.regeneratePreviewAndThumbnail(
        originalPath: oldPage.originalPath,
        proxyPath: oldPage.proxyPath,
        newPreviewPath: newPreviewPath,
        newThumbPath: newThumbPath,
        edit: nextEdit,
      );

      final latest = state;
      if (latest is! ScannerSessionActive) break;
      final updatedPages = latest.session.pages.map((p) {
        if (p.id == oldPage.id) {
          return p.copyWith(
            edit: nextEdit,
            editRevision: nextRev,
            editedPreviewPath: newPreviewPath,
            thumbPath: newThumbPath,
          );
        }
        return p;
      }).toList();
      state = ScannerSessionActive(
        session: latest.session.copyWith(pages: updatedPages),
        selectedPageIndex: latest.selectedPageIndex,
      );

      _evictFromImageCache(oldPage.thumbPath);
      if (oldPage.editedPreviewPath != null &&
          oldPage.editedPreviewPath != oldPage.proxyPath) {
        _evictFromImageCache(oldPage.editedPreviewPath!);
      }
    }
  }

  /// Estimates total export size in bytes by encoding page 1 and multiplying.
  Future<int?> estimateExportBytes(ExportOptions options) async {
    final current = state;
    if (current is! ScannerSessionActive || current.session.isEmpty) {
      return null;
    }
    try {
      if (_estimateRunner != null) {
        return await _estimateRunner(options, current.session);
      }
      final first = current.session.pages.first;
      final bytes = await ScanImageProcessor.renderExportPageBytes(
        originalPath: first.originalPath,
        edit: first.edit,
        format: options.format,
        quality: options.quality,
      );
      return bytes.length * current.session.pageCount;
    } on Object {
      return null;
    }
  }

  void cancelExport() {
    _exportCancelled = true;
  }

  /// Exports all pages from their originals into the `Convertly` folder via [FileSaver].
  Future<ScanExportState> exportDocument(ExportOptions options) async {
    final current = state;
    if (current is! ScannerSessionActive || current.session.isEmpty) {
      return const ScanExportFailure(
        friendlyMessage: 'There are no pages to save.',
        nextAction: 'Scan or import at least one page first.',
      );
    }

    _exportCancelled = false;
    final session = current.session;
    final pages = session.pages;
    final total = pages.length;
    final safeBaseName = DeviceFileSaver.stripExtension(
      DeviceFileSaver.sanitizeFileName(
        options.name,
        fallbackBase: ExportOptions.defaultNameForDate(DateTime.now()),
      ),
    );

    void setExportState(ScanExportState next) {
      _exportState = next;
      if (!_exportController.isClosed) {
        _exportController.add(next);
      }
    }

    setExportState(ScanExportInProgress(currentPage: 0, totalPages: total));

    final tempOutputs = <String>[];

    try {
      for (var i = 0; i < total; i++) {
        if (_exportCancelled) {
          setExportState(const ScanExportCancelled());
          return _exportState;
        }
        setExportState(
          ScanExportInProgress(currentPage: i + 1, totalPages: total),
        );

        final page = pages[i];
        final encodedBytes = await ScanImageProcessor.renderExportPageBytes(
          originalPath: page.originalPath,
          edit: page.edit,
          format: options.format,
          quality: options.quality,
        );

        if (options.format == ScanExportFormat.pdf) {
          final dims = await _decodeDimensionsInIsolate(
            encodedBytes,
            page.width,
            page.height,
          );
          final singlePdfBytes = await ScanImageProcessor.buildPdf(
            pages: [
              (bytes: encodedBytes, width: dims.width, height: dims.height),
            ],
            pageSize: options.pageSize,
          );
          final tempPagePdfPath =
              '${session.tempDirPath}${Platform.pathSeparator}export_page_${i + 1}.pdf';
          await File(tempPagePdfPath).writeAsBytes(singlePdfBytes, flush: true);
          tempOutputs.add(tempPagePdfPath);
        } else {
          final tempPagePath =
              '${session.tempDirPath}${Platform.pathSeparator}export_${i + 1}.${options.format.extension}';
          await File(tempPagePath).writeAsBytes(encodedBytes, flush: true);
          tempOutputs.add(tempPagePath);
        }
      }

      if (_exportCancelled) {
        setExportState(const ScanExportCancelled());
        return _exportState;
      }

      final List<SavedFile> savedFiles;
      if (options.format == ScanExportFormat.pdf) {
        final String finalPdfPath;
        if (tempOutputs.length == 1) {
          finalPdfPath = tempOutputs.first;
        } else {
          finalPdfPath =
              '${session.tempDirPath}${Platform.pathSeparator}export_merged.pdf';
          final inputPaths = List<String>.unmodifiable(tempOutputs);
          tempOutputs.add(finalPdfPath);
          await _mergePdfsInIsolate(inputPaths, finalPdfPath, total);
        }
        final saved = await _fileSaver.saveFile(
          tempFilePath: finalPdfPath,
          displayName: '$safeBaseName.pdf',
          mimeType: options.format.mimeType,
        );
        savedFiles = [saved];
      } else if (tempOutputs.length == 1) {
        final saved = await _fileSaver.saveFile(
          tempFilePath: tempOutputs.first,
          displayName: '$safeBaseName.${options.format.extension}',
          mimeType: options.format.mimeType,
        );
        savedFiles = [saved];
      } else {
        savedFiles = await _fileSaver.saveMultipleFiles(
          tempFilePaths: tempOutputs,
          baseDisplayName: safeBaseName,
          extension: options.format.extension,
          mimeType: options.format.mimeType,
        );
      }

      final success = ScanExportSuccess(
        savedFiles: savedFiles,
        format: options.format,
        pageCount: total,
        displayName: savedFiles.length == 1
            ? savedFiles.first.name
            : '$safeBaseName (${savedFiles.length} ${options.format.label} files)',
      );
      final firstSaved = savedFiles.first;
      _onRecordSaved?.call(
        ScanRecord(
          id: 'scan_${DateTime.now().microsecondsSinceEpoch}',
          name: success.displayName,
          format: options.format.extension,
          pageCount: total,
          sizeBytes: success.totalBytes,
          createdAt: DateTime.now(),
          uri: firstSaved.uri,
          displayLocation: firstSaved.displayLocation,
        ),
        pages.first.thumbPath,
      );
      setExportState(success);
      // Clean up session temp folder after a successful save.
      await discardSession();
      return success;
      // ignore: avoid_catching_errors, surfaces friendly memory error to the user
    } on OutOfMemoryError {
      setExportState(
        const ScanExportFailure(
          friendlyMessage: 'This document is too large for your device memory.',
          nextAction: 'Try saving at a lower quality preset.',
          canReduceQuality: true,
        ),
      );
      return _exportState;
    } on AppError catch (e) {
      setExportState(
        ScanExportFailure(
          friendlyMessage: e.friendlyMessage,
          nextAction: e.nextAction,
          canReduceQuality: e is StorageFullError || e is LocalOutOfMemoryError,
        ),
      );
      return _exportState;
    } on Object {
      setExportState(
        const ScanExportFailure(
          friendlyMessage: 'Could not save the scanned document.',
          nextAction: 'Check available storage and try again.',
        ),
      );
      return _exportState;
    } finally {
      for (final path in tempOutputs) {
        try {
          final file = File(path);
          if (file.existsSync()) {
            await file.delete();
          }
        } on Object {
          // Best-effort temp cleanup.
        }
      }
    }
  }

  /// Discards the active session and deletes its temp directory.
  Future<void> discardSession() async {
    final current = state;
    if (current is ScannerSessionActive) {
      await _storage.deleteSessionDir(current.session.tempDirPath);
    }
    state = const ScannerSessionIdle();
  }

  @override
  void dispose() {
    unawaited(_exportController.close());
    super.dispose();
  }
}

Future<({int width, int height})> _decodeDimensionsInIsolate(
  Uint8List bytes,
  int fallbackWidth,
  int fallbackHeight,
) {
  return Isolate.run(() {
    final decoded = img.decodeImage(bytes);
    return (
      width: decoded?.width ?? fallbackWidth,
      height: decoded?.height ?? fallbackHeight,
    );
  });
}

Future<void> _mergePdfsInIsolate(
  List<String> inputPaths,
  String outputPath,
  int maxPages,
) {
  return Isolate.run(
    () => LocalPdfOpsConverter.merge(
      LocalIsolateRequest(
        inputPaths: inputPaths,
        outputPath: outputPath,
        sourceFormat: 'pdf',
        targetFormat: 'pdf',
        options: const <String, dynamic>{},
        maxPages: maxPages,
        action: 'merge',
      ),
      (_, _, _) {},
    ),
  );
}
