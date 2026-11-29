import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sealed states for Splash / backend wake-up checks.
sealed class ServerStatusState {
  const ServerStatusState();
}

final class ServerChecking extends ServerStatusState {
  const ServerChecking();
}

final class ServerWaking extends ServerStatusState {
  const ServerWaking({required this.elapsedSeconds});

  final int elapsedSeconds;
}

final class ServerReady extends ServerStatusState {
  const ServerReady({required this.health});

  final HealthStatus health;
}

final class ServerUnreachable extends ServerStatusState {
  const ServerUnreachable();
}

final class ServerOffline extends ServerStatusState {
  const ServerOffline();
}

/// Pings `/health` with exponential backoff + jitter and handles offline/background states.
class ServerStatusNotifier extends StateNotifier<ServerStatusState> {
  ServerStatusNotifier({
    required HealthRepository healthRepository,
    required FormatsService formatsService,
    Connectivity? connectivity,
    Duration wakingThreshold = const Duration(seconds: 3),
    Duration maxWait = const Duration(seconds: 90),
    Duration readyRecheckInterval = const Duration(minutes: 5),
    Random? random,
    bool listenToConnectivity = true,
  }) : _healthRepository = healthRepository,
       _formatsService = formatsService,
       _connectivity = connectivity ?? Connectivity(),
       _wakingThreshold = wakingThreshold,
       _maxWait = maxWait,
       _readyRecheckInterval = readyRecheckInterval,
       _random = random ?? Random(),
       _listenToConnectivity = listenToConnectivity,
       super(const ServerChecking());

  final HealthRepository _healthRepository;
  final FormatsService _formatsService;
  final Connectivity _connectivity;
  final Duration _wakingThreshold;
  final Duration _maxWait;
  final Duration _readyRecheckInterval;
  final Random _random;
  final bool _listenToConnectivity;

  static const List<int> _backoffSeconds = [1, 2, 4, 5];

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _elapsedTimer;
  Timer? _retryTimer;
  Timer? _readyRecheckTimer;
  CancelToken? _activeCancelToken;

  DateTime? _startedAt;
  int _attempt = 0;
  bool _inForeground = true;
  bool _isRunning = false;
  bool _disposed = false;

  /// Starts listening for connectivity changes and runs the initial `/health` check.
  Future<void> start() async {
    if (_listenToConnectivity) {
      try {
        _connectivitySub ??= _connectivity.onConnectivityChanged.listen(
          (results) {
            if (_disposed) return;
            final isOffline =
                results.isEmpty ||
                results.every((r) => r == ConnectivityResult.none);
            if (isOffline) {
              _pauseTimers();
              state = const ServerOffline();
            } else if (state is ServerOffline || state is ServerUnreachable) {
              unawaited(retry());
            }
          },
          onError: (Object _) {},
        );
      } on Object catch (_) {
        // Connectivity stream may be unavailable in headless test environments.
      }
    }

    await _runCheckLoop();
  }

  /// Retries the `/health` check from scratch.
  Future<void> retry() async {
    _pauseTimers();
    _attempt = 0;
    _startedAt = null;
    state = const ServerChecking();
    await _runCheckLoop();
  }

  /// Pauses retries when backgrounded and resumes when foregrounded.
  void setAppInForeground({required bool inForeground}) {
    _inForeground = inForeground;
    if (!inForeground) {
      _pauseTimers();
    } else if (state is ServerReady) {
      _scheduleReadyRecheck();
    } else if (_isRunning &&
        state is! ServerReady &&
        state is! ServerUnreachable &&
        state is! ServerOffline) {
      unawaited(_attemptCheck());
    }
  }

  Future<void> _runCheckLoop() async {
    if (_disposed) return;
    _isRunning = true;

    try {
      final connectivity = await _connectivity.checkConnectivity();
      final isOffline =
          connectivity.isEmpty ||
          connectivity.every((r) => r == ConnectivityResult.none);
      if (isOffline) {
        _isRunning = false;
        state = const ServerOffline();
        return;
      }
    } on Object catch (_) {
      // If connectivity check itself fails (e.g. web/test), proceed to HTTP check.
    }

    _startedAt ??= DateTime.now();
    _startElapsedTicker();
    await _attemptCheck();
  }

  void _startElapsedTicker() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_inForeground || !_isRunning) return;
      final started = _startedAt;
      if (started == null) return;
      final elapsed = DateTime.now().difference(started);
      if (elapsed >= _maxWait) {
        _pauseTimers();
        _isRunning = false;
        state = const ServerUnreachable();
        return;
      }
      if (elapsed >= _wakingThreshold && state is! ServerReady) {
        state = ServerWaking(elapsedSeconds: elapsed.inSeconds);
      }
    });
  }

  Future<void> _attemptCheck() async {
    if (_disposed || !_inForeground || !_isRunning) return;
    final started = _startedAt ?? DateTime.now();
    if (DateTime.now().difference(started) >= _maxWait) {
      _pauseTimers();
      _isRunning = false;
      state = const ServerUnreachable();
      return;
    }

    _activeCancelToken?.cancel();
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    try {
      final health = await _healthRepository.checkHealth(
        cancelToken: cancelToken,
      );
      if (_disposed) return;

      _formatsService.updateOverallMaxFileSizeMb(health.maxFileSizeMb);
      try {
        await _formatsService.refresh();
      } on Object catch (_) {
        // Formats prefetch failure shouldn't block if disk cache exists;
        // Home/Tools will also handle refresh/retry gracefully.
      }

      _pauseTimers();
      _isRunning = false;
      state = ServerReady(health: health);
      _scheduleReadyRecheck();
    } on Object catch (e) {
      if (_disposed ||
          CancelToken.isCancel(
            e is DioException
                ? e
                : DioException(requestOptions: RequestOptions()),
          )) {
        return;
      }
      final elapsed = DateTime.now().difference(started);
      if (elapsed >= _maxWait) {
        _pauseTimers();
        _isRunning = false;
        state = const ServerUnreachable();
        return;
      }

      final baseSec =
          _backoffSeconds[_attempt < _backoffSeconds.length
              ? _attempt
              : _backoffSeconds.length - 1];
      _attempt++;
      final jitterMs = _random.nextInt(400);
      final delay = Duration(seconds: baseSec, milliseconds: jitterMs);

      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () {
        if (!_disposed && _inForeground && _isRunning) {
          unawaited(_attemptCheck());
        }
      });
    }
  }

  void _scheduleReadyRecheck() {
    if (_disposed || !_inForeground) return;
    _readyRecheckTimer?.cancel();
    _readyRecheckTimer = Timer(_readyRecheckInterval, () {
      if (_disposed || !_inForeground) return;
      unawaited(_recheckWhileReady());
    });
  }

  Future<void> _recheckWhileReady() async {
    if (_disposed || !_inForeground) return;
    try {
      final health = await _healthRepository.checkHealth();
      if (_disposed) return;
      _formatsService.updateOverallMaxFileSizeMb(health.maxFileSizeMb);
      state = ServerReady(health: health);
      _scheduleReadyRecheck();
    } on Object catch (_) {
      if (_disposed || !_inForeground) return;
      await retry();
    }
  }

  void _pauseTimers() {
    _retryTimer?.cancel();
    _elapsedTimer?.cancel();
    _readyRecheckTimer?.cancel();
    _activeCancelToken?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _pauseTimers();
    unawaited(_connectivitySub?.cancel());
    super.dispose();
  }
}
