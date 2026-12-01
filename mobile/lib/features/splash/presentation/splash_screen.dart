import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Screen 00 – Splash (Local Initialization).
///
/// Displays the Convertly brand for a short minimum duration (2–3 s) while
/// local state (settings, cached formats / bundled snapshot, local engine)
/// initializes. Never waits for network or displays server status/errors.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    this.minimumDisplayDuration = const Duration(milliseconds: 2200),
    super.key,
  });

  final Duration minimumDisplayDuration;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _navigated = false;
  Timer? _minDelayTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeAndProceed());
  }

  @override
  void dispose() {
    _minDelayTimer?.cancel();
    super.dispose();
  }

  Future<void> _initializeAndProceed() async {
    final delayCompleter = Completer<void>();
    _minDelayTimer = Timer(widget.minimumDisplayDuration, () {
      if (!delayCompleter.isCompleted) delayCompleter.complete();
    });
    final localInit = _warmUpLocalState();

    await Future.wait([delayCompleter.future, localInit]);
    if (!mounted || _navigated) return;
    _navigated = true;

    if (AppConfig.serverToolsEnabled &&
        ref.read(conversionControllerProvider.notifier).hasPersistedJob) {
      context.go(AppRoutes.processing);
      return;
    }
    if (!AppConfig.serverToolsEnabled) {
      unawaited(
        ref
            .read(conversionControllerProvider.notifier)
            .resumePersistedJobIfAny(),
      );
    }
    context.go(AppRoutes.home);
  }

  Future<void> _warmUpLocalState() async {
    // Load theme/haptics preferences, cached/snapshot formats, and local engine
    // without blocking on any network call.
    ref.read(settingsServiceProvider)
      ..loadThemeMode()
      ..loadHapticsEnabled();
    ref.read(formatsServiceProvider).loadFromDiskOrSnapshot();
    ref.read(localEngineProvider);
    if (AppConfig.serverToolsEnabled) {
      // Start the background server monitor without awaiting it.
      ref.read(serverStatusProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              child: Column(
                children: [
                  const SizedBox(height: AppSpacing.xxl),
                  const Spacer(),
                  Container(
                    width: 104,
                    height: 104,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: colors.cardBackground,
                      borderRadius: AppRadius.xlAll,
                      border: Border.all(color: colors.border),
                    ),
                    child: const BrandMark(size: 72),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'Convertly',
                    style: textTheme.headlineLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Universal File Converter',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.secondaryText,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Spacer(),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
