import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 00 – Splash (Server Wake-up Check).
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _navigated = false;

  void _goHome({bool offlineMode = false}) {
    if (_navigated || !mounted) return;
    _navigated = true;
    if (!offlineMode &&
        ref.read(conversionControllerProvider.notifier).hasPersistedJob) {
      context.go(AppRoutes.processing);
      return;
    }
    context.go(
      offlineMode ? '${AppRoutes.home}?offline=1' : AppRoutes.home,
    );
  }

  String _statusMessage(ServerStatusState state) {
    return switch (state) {
      ServerChecking() || ServerWaking() => 'Connecting to Convertly...',
      ServerReady() => 'Connected. Opening Convertly...',
      ServerUnreachable() => "We couldn't reach the server.",
      ServerOffline() => "You're offline.",
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final statusState = ref.watch(serverStatusProvider);
    final hasCachedFormats = ref.watch(formatsServiceProvider).hasCachedCatalog;

    ref.listen<ServerStatusState>(serverStatusProvider, (previous, next) {
      if (!mounted) return;
      final message = _statusMessage(next);
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          message,
          Directionality.of(context),
        ),
      );
      if (next is ServerReady) {
        Future<void>.delayed(const Duration(milliseconds: 250), () {
          if (mounted) _goHome();
        });
      }
    });

    // Handle the case where ServerReady was already emitted before first build.
    if (statusState is ServerReady && !_navigated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _goHome();
      });
    }

    final isCheckingOrWaking =
        statusState is ServerChecking || statusState is ServerWaking;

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
                  // Brand Block matching Stitch centered tile + title + tagline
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
                  // Status & Action Block
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isCheckingOrWaking) ...[
                          ClipRRect(
                            borderRadius: AppRadius.fullAll,
                            child: LinearProgressIndicator(
                              minHeight: 6,
                              backgroundColor: colors.border,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _statusMessage(statusState),
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (statusState is ServerUnreachable) ...[
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton.icon(
                            onPressed: () =>
                                ref.read(serverStatusProvider.notifier).retry(),
                            icon: const Icon(Symbols.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                        if ((statusState is ServerUnreachable ||
                                statusState is ServerOffline) &&
                            hasCachedFormats) ...[
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton(
                            onPressed: () => _goHome(offlineMode: true),
                            child: const Text('Continue offline'),
                          ),
                        ],
                      ],
                    ),
                  ),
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
