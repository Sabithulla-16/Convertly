import 'dart:async';
import 'dart:ui';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Opens the explanatory bottom sheet when a user taps a server-only tool
/// while offline.
Future<void> showNeedsInternetSheet(BuildContext context) {
  final colors = context.appColors;
  final textTheme = Theme.of(context).textTheme;

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.selectedBackground,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Symbols.cloud_off,
                      color: colors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Needs internet',
                      style: textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                "This conversion runs on our server and needs an internet connection. It will unlock automatically when you're online.",
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.primaryText,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('OK'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Wraps a tool card's inner content to reflect [ToolAvailability]:
/// - `available`: renders [child] normally and calls [onTap]
/// - `serverConnecting`: renders [child] enabled with a small "Server starting" note
/// - `needsInternet`: lightly blurs & dims [child] only (no glass backdrop or
///   gradients), overlays a lock/cloud-off badge with "Needs internet", sets
///   accessibility semantics, and opens [showNeedsInternetSheet] on tap.
class ToolAvailabilityCard extends StatelessWidget {
  const ToolAvailabilityCard({
    required this.toolName,
    required this.availability,
    required this.onTap,
    required this.child,
    this.compact = false,
    super.key,
  });

  final String toolName;
  final ToolAvailability availability;
  final VoidCallback onTap;
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final isLocked = availability.isLocked;
    final isConnecting = availability.isServerConnecting;

    final content = AnimatedOpacity(
      duration: duration,
      opacity: isLocked ? 0.55 : 1.0,
      child: ImageFiltered(
        enabled: isLocked,
        imageFilter: ImageFilter.blur(sigmaX: 2.0, sigmaY: 2.0),
        child: child,
      ),
    );

    final cardBody = Stack(
      alignment: Alignment.center,
      children: [
        ClipRect(child: content),
        if (isLocked)
          Positioned.fill(
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? AppSpacing.sm : AppSpacing.md,
                  vertical: compact ? AppSpacing.xs : AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.cardBackground,
                  borderRadius: AppRadius.fullAll,
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.cloud_off,
                      size: compact ? 14 : 16,
                      color: colors.primaryText,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        'Needs internet',
                        style:
                            (compact
                                    ? textTheme.labelSmall
                                    : textTheme.labelMedium)
                                ?.copyWith(
                                  color: colors.primaryText,
                                  fontWeight: FontWeight.w600,
                                ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (isConnecting && !compact)
          Positioned(
            right: AppSpacing.sm,
            bottom: AppSpacing.xs,
            child: Text(
              'Server starting',
              style: textTheme.labelSmall?.copyWith(
                color: colors.secondaryText,
              ),
            ),
          ),
      ],
    );

    final interactive = Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isLocked
            ? () => unawaited(showNeedsInternetSheet(context))
            : onTap,
        child: cardBody,
      ),
    );

    if (!isLocked) {
      return interactive;
    }

    return Semantics(
      container: true,
      enabled: false,
      label: '$toolName, needs internet, unavailable',
      excludeSemantics: true,
      child: interactive,
    );
  }
}

/// Listens to [serverStatusProvider] and announces `"Server tools are available"`
/// once whenever the server transitions from offline/unreachable to ready.
class ServerUnlockAnnouncer extends ConsumerStatefulWidget {
  const ServerUnlockAnnouncer({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ServerUnlockAnnouncer> createState() =>
      _ServerUnlockAnnouncerState();
}

class _ServerUnlockAnnouncerState extends ConsumerState<ServerUnlockAnnouncer> {
  bool _wasLocked = false;
  bool _announcedForCurrentReady = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<ServerStatusState>(serverStatusProvider, (previous, next) {
      if (next is ServerOffline || next is ServerUnreachable) {
        _wasLocked = true;
        _announcedForCurrentReady = false;
      } else if (next is ServerReady &&
          _wasLocked &&
          !_announcedForCurrentReady &&
          mounted) {
        _announcedForCurrentReady = true;
        _wasLocked = false;
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            'Server tools are available',
            Directionality.of(context),
          ),
        );
      }
    });

    return widget.child;
  }
}
