import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/core/services/engine_router.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/services/remote_engine.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:convertly_mobile/core/services/conversion_engine.dart'
    show ConversionInput, MultiFileConversionInput;

/// Pure-Dart conversion state machine delegating to [EngineRouter]
/// ([LocalEngine] for Class A tools, [RemoteEngine] for Class B tools).
class ConversionController extends StateNotifier<ConversionState> {
  ConversionController({
    required HealthRepository healthRepository,
    required FormatsService formatsService,
    required UploadRepository uploadRepository,
    required JobsRepository jobsRepository,
    required SharedPreferences prefs,
    EngineRouter? engineRouter,
    LocalEngine? localEngine,
    RemoteEngine? remoteEngine,
  }) : _prefs = prefs,
       _ownsRouter = engineRouter == null,
       _router =
           engineRouter ??
           EngineRouter(
             localEngine: localEngine ?? LocalEngine(),
             remoteEngine:
                 remoteEngine ??
                 RemoteEngine(
                   healthRepository: healthRepository,
                   formatsService: formatsService,
                   uploadRepository: uploadRepository,
                   jobsRepository: jobsRepository,
                   prefs: prefs,
                 ),
             formatsService: formatsService,
           ),
       super(const ConversionIdle());

  static const String _activeJobIdKey = 'active_conversion_job_id';

  final SharedPreferences _prefs;
  final EngineRouter _router;
  final bool _ownsRouter;

  ConversionEngine? _activeEngine;
  StreamSubscription<ConversionState>? _engineSub;
  bool _disposed = false;
  List<ConversionInput>? _lastInputs;
  Map<String, dynamic> _lastExtraOptions = const {};

  bool get hasPersistedJob {
    if (!AppConfig.serverToolsEnabled) return false;
    final saved = _prefs.getString(_activeJobIdKey);
    return saved != null && saved.isNotEmpty;
  }

  void selectFile({
    required String filename,
    required int sizeBytes,
    required String sourceFormat,
    String? targetFormat,
  }) {
    unawaited(_engineSub?.cancel());
    state = ConversionFileSelected(
      filename: filename,
      sizeBytes: sizeBytes,
      sourceFormat: sourceFormat.toLowerCase(),
      targetFormat: targetFormat?.toLowerCase(),
    );
  }

  /// Runs a single-file conversion flow.
  Future<void> startConversion(ConversionInput input) {
    return startMultiFileConversion([input]);
  }

  /// Routes the conversion to [LocalEngine] or [RemoteEngine] via [EngineRouter]
  /// and forwards its emitted [ConversionState] updates.
  Future<void> startMultiFileConversion(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) async {
    if (inputs.isEmpty) return;
    final primary = inputs.first;
    _lastInputs = inputs;
    _lastExtraOptions = extraOptions;

    final src = primary.sourceFormat.toLowerCase();
    final dst = primary.targetFormat.toLowerCase();
    final action = extraOptions['action']?.toString();

    await _engineSub?.cancel();
    _engineSub = null;

    final engine = _router.route(src, dst, action: action);
    if (engine == null) {
      state = ConversionFailed(
        error: ValidationError(
          friendlyMessage:
              'Converting ${src.toUpperCase()} to ${dst.toUpperCase()} is not supported.',
          nextAction: 'Choose another output format.',
        ),
        canRetry: false,
        filename: primary.filename,
        sourceFormat: src,
        targetFormat: dst,
      );
      return;
    }

    _activeEngine = engine;
    final completer = Completer<void>();
    var fellBackToRemote = false;

    _engineSub = engine
        .convert(inputs, extraOptions: extraOptions)
        .listen(
          (nextState) {
            if (AppConfig.serverToolsEnabled &&
                nextState is ConversionFailed &&
                !fellBackToRemote &&
                engine.type == ConversionEngineType.local &&
                dst == 'webp' &&
                _router.remoteEngine.supports(src, dst, action: action)) {
              fellBackToRemote = true;
              unawaited(_fallbackToRemote(inputs, extraOptions, completer));
              return;
            }
            if (!_disposed) {
              state = nextState;
            }
            if (engine.type == ConversionEngineType.remote &&
                (nextState is ConversionQueued ||
                    nextState is ConversionProcessing ||
                    nextState is ConversionDone ||
                    nextState is ConversionFailed ||
                    nextState is ConversionExpired ||
                    nextState is ConversionCancelled)) {
              if (!completer.isCompleted) completer.complete();
            }
          },
          onError: (Object _) {
            if (!_disposed) {
              state = ConversionFailed(
                error: const UnknownError(requestId: 'local'),
                canRetry: true,
                filename: primary.filename,
                sourceFormat: src,
                targetFormat: dst,
              );
            }
            if (!completer.isCompleted) completer.complete();
          },
          onDone: () {
            if (!fellBackToRemote && !completer.isCompleted) {
              completer.complete();
            }
          },
        );

    await completer.future;
  }

  Future<void> _fallbackToRemote(
    List<ConversionInput> inputs,
    Map<String, dynamic> extraOptions,
    Completer<void> completer,
  ) async {
    await _engineSub?.cancel();
    _engineSub = null;
    final remote = _router.remoteEngine;
    _activeEngine = remote;

    _engineSub = remote
        .convert(inputs, extraOptions: extraOptions)
        .listen(
          (nextState) {
            if (!_disposed) {
              state = nextState;
            }
            if (nextState is ConversionQueued ||
                nextState is ConversionProcessing ||
                nextState is ConversionDone ||
                nextState is ConversionFailed ||
                nextState is ConversionExpired ||
                nextState is ConversionCancelled) {
              if (!completer.isCompleted) completer.complete();
            }
          },
          onError: (Object _) {
            if (!completer.isCompleted) completer.complete();
          },
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
        );
  }

  /// Resumes a previously persisted remote job ID if the app was killed mid-conversion.
  Future<bool> resumePersistedJobIfAny() async {
    if (!AppConfig.serverToolsEnabled) {
      await _prefs.remove(_activeJobIdKey);
      return false;
    }
    _activeEngine = _router.remoteEngine;
    await _engineSub?.cancel();
    _engineSub = _router.remoteEngine.progressStream.map((p) => p.state).listen(
      (nextState) {
        if (!_disposed) {
          state = nextState;
        }
      },
    );
    return _router.remoteEngine.resumePersistedJobIfAny(
      onState: (nextState) {
        if (!_disposed) {
          state = nextState;
        }
      },
    );
  }

  Future<void> retryLast() async {
    final inputs = _lastInputs;
    if (inputs != null && inputs.isNotEmpty) {
      await startMultiFileConversion(
        inputs,
        extraOptions: _lastExtraOptions,
      );
    }
  }

  void setAppInForeground({required bool inForeground}) {
    _activeEngine?.setAppInForeground(inForeground: inForeground);
  }

  Future<void> cancel() async {
    await _activeEngine?.cancel();
    await _engineSub?.cancel();
    _engineSub = null;
    if (_lastExtraOptions.containsKey('password')) {
      final sanitized = Map<String, dynamic>.from(_lastExtraOptions)
        ..remove('password');
      _lastExtraOptions = sanitized;
    }
    if (!_disposed) {
      state = const ConversionCancelled();
    }
  }

  Future<void> reset() async {
    await _activeEngine?.cancel();
    await _engineSub?.cancel();
    _engineSub = null;
    _activeEngine = null;
    _lastInputs = null;
    _lastExtraOptions = const {};
    await _prefs.remove(_activeJobIdKey);
    if (!_disposed) {
      state = const ConversionIdle();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_engineSub?.cancel());
    if (_ownsRouter) {
      _router.localEngine.dispose();
      _router.remoteEngine.dispose();
    }
    super.dispose();
  }
}
