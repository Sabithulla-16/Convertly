import 'dart:async';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remote [ConversionEngine] wrapping the existing backend upload/job/poll flow
/// without changing its behavior.
class RemoteEngine implements ConversionEngine {
  RemoteEngine({
    required HealthRepository healthRepository,
    required FormatsService formatsService,
    required UploadRepository uploadRepository,
    required JobsRepository jobsRepository,
    required SharedPreferences prefs,
  }) : _healthRepository = healthRepository,
       _formatsService = formatsService,
       _uploadRepository = uploadRepository,
       _jobsRepository = jobsRepository,
       _prefs = prefs;

  static const String _activeJobIdKey = 'active_conversion_job_id';
  static const List<int> _pollIntervalsSeconds = [1, 3, 5];

  final HealthRepository _healthRepository;
  final FormatsService _formatsService;
  final UploadRepository _uploadRepository;
  final JobsRepository _jobsRepository;
  final SharedPreferences _prefs;

  final StreamController<ConversionProgress> _progressController =
      StreamController<ConversionProgress>.broadcast();

  StreamController<ConversionState>? _activeStateController;
  CancelToken? _cancelToken;
  Timer? _pollTimer;
  Timer? _elapsedTimer;
  Timer? _countdownTimer;

  DateTime? _startedAt;
  int _pollAttempt = 0;
  bool _inForeground = true;
  bool _isCancelled = false;
  bool _disposed = false;
  String? _activeJobId;
  List<ConversionInput>? _lastInputs;
  Map<String, dynamic> _lastExtraOptions = const {};
  ConversionState _latestState = const ConversionIdle();

  ConversionInput? get _lastInput =>
      (_lastInputs != null && _lastInputs!.isNotEmpty)
      ? _lastInputs!.first
      : null;

  bool get hasPersistedJob {
    final saved = _prefs.getString(_activeJobIdKey);
    return saved != null && saved.isNotEmpty;
  }

  @override
  ConversionEngineType get type => ConversionEngineType.remote;

  @override
  Stream<ConversionProgress> get progressStream => _progressController.stream;

  @override
  bool supports(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    return _formatsService.isSupported(sourceFormat, targetFormat);
  }

  @override
  Stream<ConversionState> convert(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) {
    final controller = StreamController<ConversionState>();
    _activeStateController = controller;
    unawaited(_startMultiFileConversion(inputs, extraOptions: extraOptions));
    return controller.stream;
  }

  void _emit(
    ConversionState state, {
    String stage = 'processing',
    int currentItem = 0,
    int totalItems = 0,
    double? fraction,
    bool closeAfter = false,
  }) {
    if (_disposed) return;
    _latestState = state;
    final ctrl = _activeStateController;
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(state);
      if (closeAfter) {
        unawaited(ctrl.close());
      }
    }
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

  Future<void> _startMultiFileConversion(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) async {
    if (inputs.isEmpty) {
      await _activeStateController?.close();
      return;
    }
    final primary = inputs.first;
    _resetTimers();
    _isCancelled = false;
    _lastInputs = inputs;
    _lastExtraOptions = extraOptions;
    _pollAttempt = 0;
    _startedAt = DateTime.now();

    final src = primary.sourceFormat.toLowerCase();
    final dst = primary.targetFormat.toLowerCase();
    final totalAllBytes = inputs.fold<int>(
      0,
      (sum, item) => sum + item.sizeBytes,
    );

    _emit(
      ConversionValidating(
        filename: inputs.length == 1
            ? primary.filename
            : '${inputs.length} files (${primary.filename})',
        sourceFormat: src,
        targetFormat: dst,
      ),
      stage: 'validating',
    );

    for (final item in inputs) {
      if (item.sizeBytes <= 0) {
        _emit(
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
          closeAfter: true,
        );
        return;
      }

      final maxBytes = _formatsService.limitsFor(item.sourceFormat);
      if (item.sizeBytes > maxBytes) {
        final maxMb = (maxBytes / (1024 * 1024)).round();
        final actualMb = (item.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
        _emit(
          ConversionFailed(
            error: ValidationError(
              friendlyMessage:
                  '${item.sourceFormat.toUpperCase()} files must be under $maxMb MB. Yours is $actualMb MB.',
              nextAction: 'Choose a smaller file.',
            ),
            canRetry: false,
            filename: item.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
          closeAfter: true,
        );
        return;
      }
    }

    final overallLimitBytes =
        _formatsService.overallMaxFileSizeMb * 1024 * 1024;
    if (inputs.length > 1 && totalAllBytes > overallLimitBytes) {
      final maxMb = _formatsService.overallMaxFileSizeMb;
      final actualMb = (totalAllBytes / (1024 * 1024)).toStringAsFixed(1);
      _emit(
        ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                'Total size ($actualMb MB) exceeds the $maxMb MB limit.',
            nextAction: 'Remove some files and try again.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
        closeAfter: true,
      );
      return;
    }

    if (!_formatsService.isSupported(src, dst)) {
      _emit(
        ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                'Converting ${src.toUpperCase()} to ${dst.toUpperCase()} is not supported.',
            nextAction: 'Choose another output format.',
          ),
          canRetry: false,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
        closeAfter: true,
      );
      return;
    }

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    try {
      // Step 1: Ensure backend is awake.
      _emit(
        ConversionWakingServer(
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
          elapsedSeconds: 0,
        ),
        stage: 'waking',
      );
      final health = await _healthRepository.checkHealth(
        cancelToken: cancelToken,
      );
      _formatsService.updateOverallMaxFileSizeMb(health.maxFileSizeMb);
      if (_isCancelled || _disposed) return;

      // Step 2 & 3: Sign and upload each file sequentially for safe memory usage.
      final uploadedPaths = <String>[];
      var completedBytes = 0;

      for (var i = 0; i < inputs.length; i++) {
        final item = inputs[i];
        if (_isCancelled || _disposed) return;

        _emit(
          ConversionUploading(
            filename: item.filename,
            sourceFormat: src,
            targetFormat: dst,
            sentBytes: 0,
            totalBytes: item.sizeBytes,
            currentFileIndex: i + 1,
            totalFiles: inputs.length,
            overallSentBytes: completedBytes,
            overallTotalBytes: totalAllBytes,
          ),
          stage: 'uploading',
          currentItem: i + 1,
          totalItems: inputs.length,
        );

        final signed = await _uploadRepository.signUpload(
          filename: item.filename,
          sizeBytes: item.sizeBytes,
          cancelToken: cancelToken,
        );
        if (_isCancelled || _disposed) return;

        await _uploadRepository.uploadToSignedUrl(
          uploadUrl: signed.uploadUrl,
          openStream: item.openStream,
          sizeBytes: item.sizeBytes,
          contentType: item.contentType,
          cancelToken: cancelToken,
          onProgress: (sent, total) {
            if (_isCancelled || _disposed) return;
            final fileTotal = total > 0 ? total : item.sizeBytes;
            final fraction = totalAllBytes > 0
                ? ((completedBytes + sent) / totalAllBytes).clamp(0.0, 1.0)
                : 0.0;
            _emit(
              ConversionUploading(
                filename: item.filename,
                sourceFormat: src,
                targetFormat: dst,
                sentBytes: sent,
                totalBytes: fileTotal,
                currentFileIndex: i + 1,
                totalFiles: inputs.length,
                overallSentBytes: completedBytes + sent,
                overallTotalBytes: totalAllBytes,
              ),
              stage: 'uploading',
              currentItem: i + 1,
              totalItems: inputs.length,
              fraction: fraction,
            );
          },
        );
        if (_isCancelled || _disposed) return;

        completedBytes += item.sizeBytes;
        uploadedPaths.add(signed.objectPath);
      }

      // Step 4: Create conversion job.
      _emit(
        ConversionCreatingJob(
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
          sizeBytes: totalAllBytes,
        ),
        stage: 'creating_job',
      );

      final mergedOptions = <String, dynamic>{
        ...primary.options,
        ...extraOptions,
        if (uploadedPaths.length > 1)
          'extra_input_paths': uploadedPaths.sublist(1),
      };

      final job = await _jobsRepository.createJob(
        inputPath: uploadedPaths.first,
        originalFilename: primary.filename,
        sizeBytes: primary.sizeBytes,
        targetFormat: dst,
        options: mergedOptions,
        cancelToken: cancelToken,
      );
      if (_isCancelled || _disposed) return;

      _activeJobId = job.id;
      await _prefs.setString(_activeJobIdKey, job.id);
      _startElapsedTicker();
      _handleJobSnapshot(job);
    } on AppError catch (e) {
      if (_isCancelled || _disposed) return;
      if (e is ExpiredError) {
        await _clearPersistedJob();
        _emit(
          ConversionExpired(message: e.friendlyMessage),
          stage: 'expired',
          closeAfter: true,
        );
      } else {
        _emit(
          ConversionFailed(
            error: e,
            canRetry: e is! ValidationError,
            filename: primary.filename,
            sourceFormat: src,
            targetFormat: dst,
          ),
          stage: 'failed',
          closeAfter: true,
        );
      }
    } on Object catch (e) {
      if (_isCancelled || _disposed) return;
      if (e is DioException && CancelToken.isCancel(e)) {
        _emit(
          const ConversionCancelled(),
          stage: 'cancelled',
          closeAfter: true,
        );
        return;
      }
      _emit(
        ConversionFailed(
          error: const UnknownError(requestId: 'local'),
          canRetry: true,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        ),
        stage: 'failed',
        closeAfter: true,
      );
    }
  }

  @override
  Future<bool> resumePersistedJobIfAny({
    void Function(ConversionState)? onState,
  }) async {
    final savedId = _prefs.getString(_activeJobIdKey);
    if (savedId == null || savedId.isEmpty) return false;
    _activeJobId = savedId;
    _startedAt ??= DateTime.now();
    _pollAttempt = 0;
    _isCancelled = false;
    final ctrl = _activeStateController ??= StreamController<ConversionState>();
    StreamSubscription<ConversionState>? sub;
    if (onState != null) {
      sub = ctrl.stream.listen(onState);
    }
    _startElapsedTicker();
    await _pollOnce();
    if (onState != null && _latestState is! ConversionIdle) {
      onState(_latestState);
    }
    await sub?.cancel();
    return true;
  }

  @override
  void setAppInForeground({required bool inForeground}) {
    _inForeground = inForeground;
    if (!inForeground) {
      _pollTimer?.cancel();
      _elapsedTimer?.cancel();
      _countdownTimer?.cancel();
    } else if (_activeJobId != null &&
        !_isCancelled &&
        (_latestState is ConversionQueued ||
            _latestState is ConversionProcessing)) {
      _startElapsedTicker();
      unawaited(_pollOnce());
    }
  }

  @override
  Future<void> cancel() async {
    _isCancelled = true;
    _cancelToken?.cancel('Cancelled by user');
    _resetTimers();
    _clearSensitiveOptions();
    await _clearPersistedJob();
    _emit(const ConversionCancelled(), stage: 'cancelled', closeAfter: true);
  }

  Future<void> reset() async {
    _isCancelled = false;
    _cancelToken?.cancel();
    _resetTimers();
    _lastInputs = null;
    _lastExtraOptions = const {};
    await _clearPersistedJob();
    _emit(const ConversionIdle(), stage: 'idle', closeAfter: true);
  }

  void _handleJobSnapshot(ConversionJob job) {
    final elapsed = _elapsedSeconds();
    switch (job.status) {
      case BackendJobStatus.queued:
        _emit(
          ConversionQueued(
            jobId: job.id,
            filename: job.originalFilename,
            sourceFormat: job.sourceFormat,
            targetFormat: job.targetFormat,
            sizeBytes: job.sizeBytes,
            elapsedSeconds: elapsed,
          ),
          stage: 'queued',
        );
        _scheduleNextPoll();
      case BackendJobStatus.processing:
        _emit(
          ConversionProcessing(
            jobId: job.id,
            filename: job.originalFilename,
            sourceFormat: job.sourceFormat,
            targetFormat: job.targetFormat,
            sizeBytes: job.sizeBytes,
            elapsedSeconds: elapsed,
          ),
        );
        _scheduleNextPoll();
      case BackendJobStatus.done:
        _resetTimers();
        _clearSensitiveOptions();
        unawaited(_clearPersistedJob());
        _emit(
          ConversionDone(job: job),
          stage: 'done',
          fraction: 1,
          closeAfter: true,
        );
      case BackendJobStatus.failed:
        _resetTimers();
        unawaited(_clearPersistedJob());
        final code = job.errorCode?.toUpperCase();
        final message =
            job.errorMessage ?? 'The conversion could not be completed.';
        final lower = message.toLowerCase();
        final isWrongPassword =
            code == 'WRONG_PASSWORD' ||
            code == 'PASSWORD_REQUIRED' ||
            lower.contains('incorrect pdf password') ||
            lower.contains('password');
        final isCorruptOrProtected =
            code == 'CORRUPT_FILE' ||
            lower.contains('encrypt') ||
            lower.contains('corrupt') ||
            lower.contains('damaged') ||
            lower.contains('pikepdf') ||
            lower.contains('invalid pdf');
        final friendly = switch (code) {
          'WRONG_PASSWORD' => "That password isn't correct.",
          'PASSWORD_REQUIRED' => 'This PDF needs a password.',
          'CORRUPT_FILE' => "We couldn't read this file. It may be damaged.",
          'CONVERSION_TIMEOUT' ||
          'OUT_OF_MEMORY' => 'This file is too complex to convert right now.',
          'JOB_INTERRUPTED' => 'The server restarted. Please try again.',
          'INVALID_PAGE_RANGE' => 'Enter pages like 1-3, 5, 8-10.',
          'FILE_TOO_LARGE' => 'This file exceeds the maximum allowed size.',
          'UNSUPPORTED_FORMAT' => "We can't convert this file type yet.",
          _ => message,
        };
        final nextAction = switch (code) {
          'WRONG_PASSWORD' || 'PASSWORD_REQUIRED' =>
            'Go back and enter the correct password to try again.',
          'CORRUPT_FILE' => 'Remove this file and try again.',
          'CONVERSION_TIMEOUT' || 'OUT_OF_MEMORY' => 'Try a smaller file.',
          'JOB_INTERRUPTED' => 'Tap Retry to try again.',
          _ =>
            isWrongPassword
                ? 'Go back and enter the correct password to try again.'
                : (isCorruptOrProtected
                      ? 'Remove this file and try again.'
                      : 'Try again or choose another output format.'),
        };
        _clearSensitiveOptions();
        _emit(
          ConversionFailed(
            error: JobFailedError(
              friendlyMessage: friendly,
              nextAction: nextAction,
            ),
            canRetry:
                !isWrongPassword &&
                _lastInputs != null &&
                _lastInputs!.isNotEmpty,
            filename: job.originalFilename,
            sourceFormat: job.sourceFormat,
            targetFormat: job.targetFormat,
          ),
          stage: 'failed',
          closeAfter: true,
        );
      case BackendJobStatus.expired:
        _resetTimers();
        unawaited(_clearPersistedJob());
        _emit(
          const ConversionExpired(
            message:
                'This file has expired. Files are deleted 24 hours after upload.',
          ),
          stage: 'expired',
          closeAfter: true,
        );
    }
  }

  void _scheduleNextPoll({int? overrideSeconds}) {
    if (_disposed || _isCancelled || !_inForeground) return;
    final seconds =
        overrideSeconds ??
        _pollIntervalsSeconds[_pollAttempt < _pollIntervalsSeconds.length
            ? _pollAttempt
            : _pollIntervalsSeconds.length - 1];
    _pollAttempt++;
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(seconds: seconds), () {
      if (!_disposed && !_isCancelled && _inForeground) {
        unawaited(_pollOnce());
      }
    });
  }

  Future<void> _pollOnce() async {
    final jobId = _activeJobId;
    if (jobId == null || _disposed || _isCancelled || !_inForeground) return;

    try {
      final job = await _jobsRepository.getJob(
        jobId,
        cancelToken: _cancelToken,
      );
      if (_disposed || _isCancelled) return;
      _handleJobSnapshot(job);
    } on ServerBusyError catch (busy) {
      if (_disposed || _isCancelled) return;
      _startRetryAfterCountdown(busy.retryAfterSeconds);
      _scheduleNextPoll(overrideSeconds: busy.retryAfterSeconds);
    } on ExpiredError catch (e) {
      _resetTimers();
      await _clearPersistedJob();
      _emit(
        ConversionExpired(message: e.friendlyMessage),
        stage: 'expired',
        closeAfter: true,
      );
    } on AppError catch (e) {
      if (_disposed || _isCancelled) return;
      if (e is NetworkError) {
        _scheduleNextPoll();
      } else {
        _resetTimers();
        await _clearPersistedJob();
        _emit(
          ConversionFailed(
            error: e,
            canRetry: _lastInput != null,
            filename: _lastInput?.filename,
            sourceFormat: _lastInput?.sourceFormat,
            targetFormat: _lastInput?.targetFormat,
          ),
          stage: 'failed',
          closeAfter: true,
        );
      }
    }
  }

  void _startRetryAfterCountdown(int seconds) {
    _countdownTimer?.cancel();
    var remaining = seconds;
    _updateRetryCountdown(remaining);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      remaining--;
      if (remaining <= 0 || _disposed || _isCancelled) {
        timer.cancel();
        _updateRetryCountdown(null);
      } else {
        _updateRetryCountdown(remaining);
      }
    });
  }

  void _updateRetryCountdown(int? remaining) {
    final current = _latestState;
    if (current is ConversionQueued) {
      _emit(
        ConversionQueued(
          jobId: current.jobId,
          filename: current.filename,
          sourceFormat: current.sourceFormat,
          targetFormat: current.targetFormat,
          sizeBytes: current.sizeBytes,
          elapsedSeconds: current.elapsedSeconds,
          retryAfterSeconds: remaining,
        ),
        stage: 'queued',
      );
    } else if (current is ConversionProcessing) {
      _emit(
        ConversionProcessing(
          jobId: current.jobId,
          filename: current.filename,
          sourceFormat: current.sourceFormat,
          targetFormat: current.targetFormat,
          sizeBytes: current.sizeBytes,
          elapsedSeconds: current.elapsedSeconds,
          retryAfterSeconds: remaining,
        ),
      );
    }
  }

  void _startElapsedTicker() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _isCancelled || !_inForeground) return;
      final elapsed = _elapsedSeconds();
      final current = _latestState;
      if (current is ConversionQueued) {
        _emit(
          ConversionQueued(
            jobId: current.jobId,
            filename: current.filename,
            sourceFormat: current.sourceFormat,
            targetFormat: current.targetFormat,
            sizeBytes: current.sizeBytes,
            elapsedSeconds: elapsed,
            retryAfterSeconds: current.retryAfterSeconds,
          ),
          stage: 'queued',
        );
      } else if (current is ConversionProcessing) {
        _emit(
          ConversionProcessing(
            jobId: current.jobId,
            filename: current.filename,
            sourceFormat: current.sourceFormat,
            targetFormat: current.targetFormat,
            sizeBytes: current.sizeBytes,
            elapsedSeconds: elapsed,
            retryAfterSeconds: current.retryAfterSeconds,
          ),
        );
      }
    });
  }

  int _elapsedSeconds() {
    final started = _startedAt;
    if (started == null) return 0;
    return DateTime.now().difference(started).inSeconds;
  }

  void _clearSensitiveOptions() {
    if (_lastExtraOptions.containsKey('password')) {
      final sanitized = Map<String, dynamic>.from(_lastExtraOptions)
        ..remove('password');
      _lastExtraOptions = sanitized;
    }
  }

  Future<void> _clearPersistedJob() async {
    _activeJobId = null;
    await _prefs.remove(_activeJobIdKey);
  }

  void _resetTimers() {
    _pollTimer?.cancel();
    _elapsedTimer?.cancel();
    _countdownTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelToken?.cancel();
    _resetTimers();
    unawaited(_activeStateController?.close());
    unawaited(_progressController.close());
  }
}
