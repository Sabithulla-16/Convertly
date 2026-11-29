import 'dart:async';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Input payload required to run a file conversion.
class ConversionInput {
  const ConversionInput({
    required this.filename,
    required this.sizeBytes,
    required this.sourceFormat,
    required this.targetFormat,
    required this.contentType,
    required this.openStream,
    this.options = const {},
  });

  final String filename;
  final int sizeBytes;
  final String sourceFormat;
  final String targetFormat;
  final String contentType;
  final Stream<List<int>> Function() openStream;
  final Map<String, dynamic> options;
}

/// Input payload for multi-file or tool-operation conversions.
class MultiFileConversionInput {
  const MultiFileConversionInput({
    required this.inputs,
    this.extraOptions = const {},
    this.displayFilename,
  });

  final List<ConversionInput> inputs;
  final Map<String, dynamic> extraOptions;
  final String? displayFilename;

  int get totalSizeBytes =>
      inputs.fold<int>(0, (sum, item) => sum + item.sizeBytes);
}

/// Pure-Dart conversion state machine managing upload, job creation, and adaptive polling.
class ConversionController extends StateNotifier<ConversionState> {
  ConversionController({
    required HealthRepository healthRepository,
    required FormatsService formatsService,
    required UploadRepository uploadRepository,
    required JobsRepository jobsRepository,
    required SharedPreferences prefs,
  }) : _healthRepository = healthRepository,
       _formatsService = formatsService,
       _uploadRepository = uploadRepository,
       _jobsRepository = jobsRepository,
       _prefs = prefs,
       super(const ConversionIdle());

  static const String _activeJobIdKey = 'active_conversion_job_id';
  static const List<int> _pollIntervalsSeconds = [1, 3, 5];

  final HealthRepository _healthRepository;
  final FormatsService _formatsService;
  final UploadRepository _uploadRepository;
  final JobsRepository _jobsRepository;
  final SharedPreferences _prefs;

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

  ConversionInput? get _lastInput =>
      (_lastInputs != null && _lastInputs!.isNotEmpty)
      ? _lastInputs!.first
      : null;

  bool get hasPersistedJob {
    final saved = _prefs.getString(_activeJobIdKey);
    return saved != null && saved.isNotEmpty;
  }

  void selectFile({
    required String filename,
    required int sizeBytes,
    required String sourceFormat,
    String? targetFormat,
  }) {
    _resetTimers();
    _isCancelled = false;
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

  /// Runs a single-file or multi-file conversion flow:
  /// validate -> wake -> sign & upload each file sequentially -> create job -> poll.
  Future<void> startMultiFileConversion(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) async {
    if (inputs.isEmpty) return;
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

    state = ConversionValidating(
      filename: inputs.length == 1
          ? primary.filename
          : '${inputs.length} files (${primary.filename})',
      sourceFormat: src,
      targetFormat: dst,
    );

    for (final item in inputs) {
      if (item.sizeBytes <= 0) {
        state = ConversionFailed(
          error: ValidationError(
            friendlyMessage: '"${item.filename}" is empty (0 bytes).',
            nextAction: 'Remove the empty file and try again.',
          ),
          canRetry: false,
          filename: item.filename,
          sourceFormat: src,
          targetFormat: dst,
        );
        return;
      }

      final maxBytes = _formatsService.limitsFor(item.sourceFormat);
      if (item.sizeBytes > maxBytes) {
        final maxMb = (maxBytes / (1024 * 1024)).round();
        final actualMb = (item.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
        state = ConversionFailed(
          error: ValidationError(
            friendlyMessage:
                '${item.sourceFormat.toUpperCase()} files must be under $maxMb MB. Yours is $actualMb MB.',
            nextAction: 'Choose a smaller file.',
          ),
          canRetry: false,
          filename: item.filename,
          sourceFormat: src,
          targetFormat: dst,
        );
        return;
      }
    }

    final overallLimitBytes =
        _formatsService.overallMaxFileSizeMb * 1024 * 1024;
    if (inputs.length > 1 && totalAllBytes > overallLimitBytes) {
      final maxMb = _formatsService.overallMaxFileSizeMb;
      final actualMb = (totalAllBytes / (1024 * 1024)).toStringAsFixed(1);
      state = ConversionFailed(
        error: ValidationError(
          friendlyMessage:
              'Total size ($actualMb MB) exceeds the $maxMb MB limit.',
          nextAction: 'Remove some files and try again.',
        ),
        canRetry: false,
        filename: primary.filename,
        sourceFormat: src,
        targetFormat: dst,
      );
      return;
    }

    if (!_formatsService.isSupported(src, dst)) {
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

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    try {
      // Step 1: Ensure backend is awake.
      state = ConversionWakingServer(
        filename: primary.filename,
        sourceFormat: src,
        targetFormat: dst,
        elapsedSeconds: 0,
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

        state = ConversionUploading(
          filename: item.filename,
          sourceFormat: src,
          targetFormat: dst,
          sentBytes: 0,
          totalBytes: item.sizeBytes,
          currentFileIndex: i + 1,
          totalFiles: inputs.length,
          overallSentBytes: completedBytes,
          overallTotalBytes: totalAllBytes,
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
            state = ConversionUploading(
              filename: item.filename,
              sourceFormat: src,
              targetFormat: dst,
              sentBytes: sent,
              totalBytes: fileTotal,
              currentFileIndex: i + 1,
              totalFiles: inputs.length,
              overallSentBytes: completedBytes + sent,
              overallTotalBytes: totalAllBytes,
            );
          },
        );
        if (_isCancelled || _disposed) return;

        completedBytes += item.sizeBytes;
        uploadedPaths.add(signed.objectPath);
      }

      // Step 4: Create conversion job.
      state = ConversionCreatingJob(
        filename: primary.filename,
        sourceFormat: src,
        targetFormat: dst,
        sizeBytes: totalAllBytes,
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
        state = ConversionExpired(message: e.friendlyMessage);
      } else {
        state = ConversionFailed(
          error: e,
          canRetry: e is! ValidationError,
          filename: primary.filename,
          sourceFormat: src,
          targetFormat: dst,
        );
      }
    } on Object catch (e) {
      if (_isCancelled || _disposed) return;
      if (e is DioException && CancelToken.isCancel(e)) {
        state = const ConversionCancelled();
        return;
      }
      state = ConversionFailed(
        error: const UnknownError(requestId: 'local'),
        canRetry: true,
        filename: primary.filename,
        sourceFormat: src,
        targetFormat: dst,
      );
    }
  }

  /// Resumes a previously persisted job ID if the app was killed mid-conversion.
  Future<bool> resumePersistedJobIfAny() async {
    final savedId = _prefs.getString(_activeJobIdKey);
    if (savedId == null || savedId.isEmpty) return false;
    _activeJobId = savedId;
    _startedAt ??= DateTime.now();
    _pollAttempt = 0;
    _isCancelled = false;
    _startElapsedTicker();
    await _pollOnce();
    return true;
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
    _inForeground = inForeground;
    if (!inForeground) {
      _pollTimer?.cancel();
      _elapsedTimer?.cancel();
      _countdownTimer?.cancel();
    } else if (_activeJobId != null &&
        !_isCancelled &&
        (state is ConversionQueued || state is ConversionProcessing)) {
      _startElapsedTicker();
      unawaited(_pollOnce());
    }
  }

  Future<void> cancel() async {
    _isCancelled = true;
    _cancelToken?.cancel('Cancelled by user');
    _resetTimers();
    _clearSensitiveOptions();
    await _clearPersistedJob();
    state = const ConversionCancelled();
  }

  Future<void> reset() async {
    _isCancelled = false;
    _cancelToken?.cancel();
    _resetTimers();
    _lastInputs = null;
    _lastExtraOptions = const {};
    await _clearPersistedJob();
    state = const ConversionIdle();
  }

  void _handleJobSnapshot(ConversionJob job) {
    final elapsed = _elapsedSeconds();
    switch (job.status) {
      case BackendJobStatus.queued:
        state = ConversionQueued(
          jobId: job.id,
          filename: job.originalFilename,
          sourceFormat: job.sourceFormat,
          targetFormat: job.targetFormat,
          sizeBytes: job.sizeBytes,
          elapsedSeconds: elapsed,
        );
        _scheduleNextPoll();
      case BackendJobStatus.processing:
        state = ConversionProcessing(
          jobId: job.id,
          filename: job.originalFilename,
          sourceFormat: job.sourceFormat,
          targetFormat: job.targetFormat,
          sizeBytes: job.sizeBytes,
          elapsedSeconds: elapsed,
        );
        _scheduleNextPoll();
      case BackendJobStatus.done:
        _resetTimers();
        _clearSensitiveOptions();
        unawaited(_clearPersistedJob());
        state = ConversionDone(job: job);
      case BackendJobStatus.failed:
        _resetTimers();
        unawaited(_clearPersistedJob());
        final message =
            job.errorMessage ?? 'The conversion could not be completed.';
        final lower = message.toLowerCase();
        final isWrongPassword =
            lower.contains('incorrect pdf password') ||
            lower.contains('password');
        final isCorruptOrProtected =
            lower.contains('encrypt') ||
            lower.contains('corrupt') ||
            lower.contains('damaged') ||
            lower.contains('pikepdf') ||
            lower.contains('invalid pdf');
        _clearSensitiveOptions();
        state = ConversionFailed(
          error: JobFailedError(
            friendlyMessage: message,
            nextAction: isWrongPassword
                ? 'Go back and enter the correct password to try again.'
                : (isCorruptOrProtected
                      ? 'Remove this file and try again.'
                      : 'Try again or choose another output format.'),
          ),
          canRetry:
              !isWrongPassword &&
              _lastInputs != null &&
              _lastInputs!.isNotEmpty,
          filename: job.originalFilename,
          sourceFormat: job.sourceFormat,
          targetFormat: job.targetFormat,
        );
      case BackendJobStatus.expired:
        _resetTimers();
        unawaited(_clearPersistedJob());
        state = const ConversionExpired(
          message:
              'This file has expired. Files are deleted 24 hours after upload.',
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
      state = ConversionExpired(message: e.friendlyMessage);
    } on AppError catch (e) {
      if (_disposed || _isCancelled) return;
      if (e is NetworkError) {
        _scheduleNextPoll();
      } else {
        _resetTimers();
        await _clearPersistedJob();
        state = ConversionFailed(
          error: e,
          canRetry: _lastInput != null,
          filename: _lastInput?.filename,
          sourceFormat: _lastInput?.sourceFormat,
          targetFormat: _lastInput?.targetFormat,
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
    final current = state;
    if (current is ConversionQueued) {
      state = ConversionQueued(
        jobId: current.jobId,
        filename: current.filename,
        sourceFormat: current.sourceFormat,
        targetFormat: current.targetFormat,
        sizeBytes: current.sizeBytes,
        elapsedSeconds: current.elapsedSeconds,
        retryAfterSeconds: remaining,
      );
    } else if (current is ConversionProcessing) {
      state = ConversionProcessing(
        jobId: current.jobId,
        filename: current.filename,
        sourceFormat: current.sourceFormat,
        targetFormat: current.targetFormat,
        sizeBytes: current.sizeBytes,
        elapsedSeconds: current.elapsedSeconds,
        retryAfterSeconds: remaining,
      );
    }
  }

  void _startElapsedTicker() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _isCancelled || !_inForeground) return;
      final elapsed = _elapsedSeconds();
      final current = state;
      if (current is ConversionQueued) {
        state = ConversionQueued(
          jobId: current.jobId,
          filename: current.filename,
          sourceFormat: current.sourceFormat,
          targetFormat: current.targetFormat,
          sizeBytes: current.sizeBytes,
          elapsedSeconds: elapsed,
          retryAfterSeconds: current.retryAfterSeconds,
        );
      } else if (current is ConversionProcessing) {
        state = ConversionProcessing(
          jobId: current.jobId,
          filename: current.filename,
          sourceFormat: current.sourceFormat,
          targetFormat: current.targetFormat,
          sizeBytes: current.sizeBytes,
          elapsedSeconds: elapsed,
          retryAfterSeconds: current.retryAfterSeconds,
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
    super.dispose();
  }
}
