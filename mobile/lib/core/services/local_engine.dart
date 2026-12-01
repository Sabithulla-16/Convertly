import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show RootIsolateToken;

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter/services.dart' show BackgroundIsolateBinaryMessenger;

/// Request passed into a background isolate for on-device conversion.
class LocalIsolateRequest {
  const LocalIsolateRequest({
    required this.inputPaths,
    required this.outputPath,
    required this.sourceFormat,
    required this.targetFormat,
    required this.options,
    required this.maxPages,
    this.action,
  });

  final List<String> inputPaths;
  final String outputPath;
  final String sourceFormat;
  final String targetFormat;
  final Map<String, dynamic> options;
  final int maxPages;
  final String? action;
}

/// Progress or completion message sent from the worker isolate.
sealed class LocalIsolateEvent {
  const LocalIsolateEvent();
}

final class LocalIsolateProgress extends LocalIsolateEvent {
  const LocalIsolateProgress({
    required this.currentItem,
    required this.totalItems,
    required this.fraction,
  });

  final int currentItem;
  final int totalItems;
  final double fraction;
}

final class LocalIsolateCompleted extends LocalIsolateEvent {
  const LocalIsolateCompleted({
    required this.outputPath,
    required this.outputSizeBytes,
    this.warnings = const [],
  });

  final String outputPath;
  final int outputSizeBytes;
  final List<String> warnings;
}

final class LocalIsolateFailed extends LocalIsolateEvent {
  const LocalIsolateFailed({
    required this.friendlyMessage,
    required this.nextAction,
  });

  final String friendlyMessage;
  final String nextAction;
}

/// Signature for a local converter handler executed inside an isolate.
typedef LocalConversionHandler =
    Future<LocalIsolateCompleted> Function(
      LocalIsolateRequest request,
      void Function(int currentItem, int totalItems, double fraction)
      onProgress,
    );

/// On-device [ConversionEngine] that streams files from disk, enforces
/// per-operation size/page limits, runs work in a background isolate, and
/// supports immediate cancellation.
class LocalEngine implements ConversionEngine {
  LocalEngine({
    Map<String, LocalConversionHandler>? handlers,
    Future<Directory> Function()? tempDirectoryProvider,
  }) : _handlers = Map.unmodifiable(handlers ?? const {}),
       _tempDirectoryProvider =
           tempDirectoryProvider ?? _defaultTempDirectoryProvider;

  final Map<String, LocalConversionHandler> _handlers;
  final Future<Directory> Function() _tempDirectoryProvider;

  final StreamController<ConversionProgress> _progressController =
      StreamController<ConversionProgress>.broadcast();

  Isolate? _activeIsolate;
  ReceivePort? _receivePort;
  Completer<LocalIsolateCompleted?>? _activeCompleter;
  Directory? _activeWorkDir;
  bool _isCancelled = false;
  bool _disposed = false;

  static Future<Directory> _defaultTempDirectoryProvider() =>
      Directory.systemTemp.createTemp('convertly_local_');

  @override
  ConversionEngineType get type => ConversionEngineType.local;

  @override
  Stream<ConversionProgress> get progressStream => _progressController.stream;

  List<LocalToolCapability> get capabilities => LocalCapabilitiesCatalog.all;

  @override
  bool supports(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    return LocalCapabilitiesCatalog.find(
          sourceFormat,
          targetFormat,
          action: action,
        ) !=
        null;
  }

  /// Returns `true` when an on-device converter handler is registered for
  /// `(sourceFormat -> targetFormat)` (populated in Step 4).
  bool hasHandler(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    final cap = LocalCapabilitiesCatalog.find(
      sourceFormat,
      targetFormat,
      action: action,
    );
    if (cap == null) return false;
    return _handlers.containsKey(cap.key);
  }

  @override
  Stream<ConversionState> convert(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) {
    final controller = StreamController<ConversionState>();
    unawaited(_execute(inputs, extraOptions, controller));
    return controller.stream;
  }

  Future<void> _execute(
    List<ConversionInput> inputs,
    Map<String, dynamic> extraOptions,
    StreamController<ConversionState> controller,
  ) async {
    if (inputs.isEmpty) {
      await controller.close();
      return;
    }

    _isCancelled = false;
    final primary = inputs.first;
    final src = primary.sourceFormat.toLowerCase();
    final dst = primary.targetFormat.toLowerCase();
    final action = extraOptions['action']?.toString();
    final displayFilename = inputs.length == 1
        ? primary.filename
        : '${inputs.length} files (${primary.filename})';

    void emitState(
      ConversionState state, {
      String stage = 'processing',
      int currentItem = 0,
      int totalItems = 0,
      double? fraction,
    }) {
      if (_disposed || controller.isClosed) return;
      controller.add(state);
      if (!_progressController.isClosed) {
        _progressController.add(
          ConversionProgress(
            stage: stage,
            state: state,
            currentItem: currentItem,
            totalItems: totalItems,
            fraction: fraction,
          ),
        );
      }
    }

    emitState(
      ConversionValidating(
        filename: displayFilename,
        sourceFormat: src,
        targetFormat: dst,
      ),
      stage: 'validating',
    );

    final capability = LocalCapabilitiesCatalog.find(
      src,
      dst,
      action: action,
    );
    if (capability == null) {
      emitState(
        ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                'Converting ${src.toUpperCase()} to ${dst.toUpperCase()} is not supported on this device.',
            nextAction: 'Choose another output format.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
      );
      await controller.close();
      return;
    }

    // Per-operation image/file count limit.
    if (inputs.length > capability.maxImages) {
      emitState(
        ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                'You can process up to ${capability.maxImages} files at once.',
            nextAction: 'Remove some files and try again.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
      );
      await controller.close();
      return;
    }

    // Per-file and total size limits.
    final maxFileBytes = capability.maxFileSizeMb * 1024 * 1024;
    var totalBytes = 0;
    for (final item in inputs) {
      if (item.sizeBytes <= 0) {
        emitState(
          ConversionFailed(
            error: ValidationError(
              friendlyMessage: '"${item.filename}" is empty (0 bytes).',
              nextAction: 'Remove the empty file and try again.',
            ),
            canRetry: false,
            filename: item.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
        );
        await controller.close();
        return;
      }
      if (item.sizeBytes > maxFileBytes) {
        final actualMb = (item.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
        emitState(
          ConversionFailed(
            error: ValidationError(
              friendlyMessage:
                  '${item.sourceFormat.toUpperCase()} files must be under ${capability.maxFileSizeMb} MB. Yours is $actualMb MB.',
              nextAction: 'Choose a smaller file.',
            ),
            canRetry: false,
            filename: item.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
        );
        await controller.close();
        return;
      }
      totalBytes += item.sizeBytes;
    }

    final maxTotalBytes = capability.maxTotalSizeMb * 1024 * 1024;
    if (inputs.length > 1 && totalBytes > maxTotalBytes) {
      final actualMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      emitState(
        ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                'Total size ($actualMb MB) exceeds the ${capability.maxTotalSizeMb} MB limit.',
            nextAction: 'Remove some files and try again.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
      );
      await controller.close();
      return;
    }

    final handler = _handlers[capability.key];
    if (handler == null) {
      emitState(
        ConversionFailed(
          error: const JobFailedError(
            friendlyMessage:
                'On-device converter for this format is not installed yet.',
            nextAction: 'Try again after the local engine update.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
      );
      await controller.close();
      return;
    }

    Directory? workDir;
    try {
      workDir = await _tempDirectoryProvider();
      _activeWorkDir = workDir;

      // Stream inputs from disk sequentially into temporary files.
      final stagedPaths = <String>[];
      for (var i = 0; i < inputs.length; i++) {
        if (_isCancelled || _disposed) {
          emitState(const ConversionCancelled(), stage: 'cancelled');
          await controller.close();
          return;
        }
        final item = inputs[i];
        final stagedFile = File(
          '${workDir.path}${Platform.pathSeparator}in_${i}_${item.filename}',
        );
        final sink = stagedFile.openWrite();
        await for (final chunk in item.openStream()) {
          if (_isCancelled || _disposed) {
            await sink.close();
            emitState(const ConversionCancelled(), stage: 'cancelled');
            await controller.close();
            return;
          }
          sink.add(chunk);
        }
        await sink.flush();
        await sink.close();
        stagedPaths.add(stagedFile.path);
      }

      final baseName = primary.filename.contains('.')
          ? primary.filename.substring(0, primary.filename.lastIndexOf('.'))
          : primary.filename;
      final outExt = action == 'images' ? 'zip' : dst;
      final outputPath =
          '${workDir.path}${Platform.pathSeparator}${baseName}_converted.$outExt';

      final mergedOptions = <String, dynamic>{
        ...primary.options,
        ...extraOptions,
      };

      final request = LocalIsolateRequest(
        inputPaths: stagedPaths,
        outputPath: outputPath,
        sourceFormat: src,
        targetFormat: dst,
        options: mergedOptions,
        maxPages: capability.maxPages,
        action: action,
      );

      final jobId = 'local_${DateTime.now().microsecondsSinceEpoch}';
      final startedAt = DateTime.now();

      emitState(
        ConversionProcessing(
          jobId: jobId,
          filename: displayFilename,
          sourceFormat: src,
          targetFormat: dst,
          sizeBytes: totalBytes,
          elapsedSeconds: 0,
          isLocal: true,
          totalItems: inputs.length,
          progressFraction: 0,
        ),
        totalItems: inputs.length,
        fraction: 0,
      );

      final result = await _runInIsolate(
        handler: handler,
        request: request,
        onProgress: (event) {
          if (_isCancelled || _disposed) return;
          final elapsed = DateTime.now().difference(startedAt).inSeconds;
          emitState(
            ConversionProcessing(
              jobId: jobId,
              filename: displayFilename,
              sourceFormat: src,
              targetFormat: dst,
              sizeBytes: totalBytes,
              elapsedSeconds: elapsed,
              isLocal: true,
              currentItem: event.currentItem,
              totalItems: event.totalItems,
              progressFraction: event.fraction,
            ),
            currentItem: event.currentItem,
            totalItems: event.totalItems,
            fraction: event.fraction,
          );
        },
      );

      if (result == null || _isCancelled || _disposed) {
        emitState(const ConversionCancelled(), stage: 'cancelled');
        await controller.close();
        return;
      }

      final now = DateTime.now();
      emitState(
        ConversionDone(
          job: ConversionJob(
            id: jobId,
            status: BackendJobStatus.done,
            inputPath: stagedPaths.first,
            outputPath: result.outputPath,
            sourceFormat: src,
            targetFormat: dst,
            originalFilename: primary.filename,
            sizeBytes: result.outputSizeBytes,
            createdAt: startedAt,
            startedAt: startedAt,
            finishedAt: now,
            expiresAt: now.add(const Duration(days: 3650)),
            warnings: result.warnings,
          ),
        ),
        stage: 'done',
        currentItem: inputs.length,
        totalItems: inputs.length,
        fraction: 1,
      );
    } on _LocalCancelledException {
      if (!_disposed) {
        emitState(const ConversionCancelled(), stage: 'cancelled');
      }
      // ignore: avoid_catching_errors, surfaces friendly memory error to the user
    } on OutOfMemoryError {
      if (!_isCancelled && !_disposed) {
        emitState(
          ConversionFailed(
            error: const LocalOutOfMemoryError(),
            canRetry: false,
            filename: primary.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
        );
      }
    } on AppError catch (e) {
      if (!_isCancelled && !_disposed) {
        emitState(
          ConversionFailed(
            error: e,
            canRetry: true,
            filename: primary.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
        );
      }
    } on Object {
      if (!_isCancelled && !_disposed) {
        emitState(
          ConversionFailed(
            error: const JobFailedError(
              friendlyMessage:
                  'The file could not be converted on this device.',
              nextAction: 'Check the file and try again.',
            ),
            canRetry: true,
            filename: primary.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
        );
      }
    } finally {
      if (_isCancelled && workDir != null) {
        unawaited(_cleanupDir(workDir));
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  Future<LocalIsolateCompleted?> _runInIsolate({
    required LocalConversionHandler handler,
    required LocalIsolateRequest request,
    required void Function(LocalIsolateProgress) onProgress,
  }) async {
    final receivePort = ReceivePort();
    _receivePort = receivePort;
    final completer = Completer<LocalIsolateCompleted?>();
    _activeCompleter = completer;

    late final StreamSubscription<dynamic> sub;
    sub = receivePort.listen((message) {
      if (message is LocalIsolateProgress) {
        onProgress(message);
      } else if (message is LocalIsolateCompleted) {
        if (!completer.isCompleted) {
          completer.complete(message);
        }
        unawaited(sub.cancel());
        receivePort.close();
      } else if (message is LocalIsolateFailed) {
        if (!completer.isCompleted) {
          completer.completeError(
            JobFailedError(
              friendlyMessage: message.friendlyMessage,
              nextAction: message.nextAction,
            ),
          );
        }
        unawaited(sub.cancel());
        receivePort.close();
      }
    });

    _activeIsolate = await Isolate.spawn<_IsolatePayload>(
      _isolateEntrypoint,
      _IsolatePayload(
        sendPort: receivePort.sendPort,
        request: request,
        handler: handler,
        rootToken: RootIsolateToken.instance,
      ),
    );

    try {
      return await completer.future;
    } finally {
      _activeIsolate = null;
      _receivePort = null;
      _activeCompleter = null;
    }
  }

  static Future<void> _isolateEntrypoint(_IsolatePayload payload) async {
    if (payload.rootToken != null) {
      BackgroundIsolateBinaryMessenger.ensureInitialized(payload.rootToken!);
    }
    try {
      final result = await payload.handler(
        payload.request,
        (current, total, fraction) {
          payload.sendPort.send(
            LocalIsolateProgress(
              currentItem: current,
              totalItems: total,
              fraction: fraction,
            ),
          );
        },
      );
      payload.sendPort.send(result);
    } on AppError catch (e) {
      payload.sendPort.send(
        LocalIsolateFailed(
          friendlyMessage: e.friendlyMessage,
          nextAction: e.nextAction,
        ),
      );
    } on Object catch (_) {
      payload.sendPort.send(
        const LocalIsolateFailed(
          friendlyMessage: 'The file could not be processed.',
          nextAction: 'Check the file and try again.',
        ),
      );
    }
  }

  @override
  Future<void> cancel() async {
    _isCancelled = true;
    _activeIsolate?.kill(priority: Isolate.immediate);
    _activeIsolate = null;
    _receivePort?.close();
    _receivePort = null;
    final completer = _activeCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
    _activeCompleter = null;
    final dir = _activeWorkDir;
    _activeWorkDir = null;
    if (dir != null) {
      await _cleanupDir(dir);
    }
  }

  Future<void> _cleanupDir(Directory dir) async {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } on Object catch (_) {
      // Best-effort temp cleanup.
    }
  }

  @override
  void setAppInForeground({required bool inForeground}) {
    // Local isolate continues running regardless of background/foreground transitions.
  }

  @override
  Future<bool> resumePersistedJobIfAny() async => false;

  @override
  void dispose() {
    _disposed = true;
    unawaited(cancel());
    unawaited(_progressController.close());
  }
}

class _LocalCancelledException implements Exception {
  const _LocalCancelledException();
}

class _IsolatePayload {
  const _IsolatePayload({
    required this.sendPort,
    required this.request,
    required this.handler,
    this.rootToken,
  });

  final SendPort sendPort;
  final LocalIsolateRequest request;
  final LocalConversionHandler handler;
  final RootIsolateToken? rootToken;
}
