import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/engine_router.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Query key for looking up availability of a `(source, target, action)` tool.
@immutable
class ToolAvailabilityQuery {
  const ToolAvailabilityQuery({
    required this.sourceFormat,
    required this.targetFormat,
    this.action,
  });

  final String sourceFormat;
  final String targetFormat;
  final String? action;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ToolAvailabilityQuery &&
        other.sourceFormat == sourceFormat &&
        other.targetFormat == targetFormat &&
        other.action == action;
  }

  @override
  int get hashCode => Object.hash(sourceFormat, targetFormat, action);
}

/// Computes live [ToolAvailability] for any tool or format pair based on
/// [EngineRouter] classification and [serverStatusProvider].
final ProviderFamily<ToolAvailability, ToolAvailabilityQuery>
toolAvailabilityProvider =
    Provider.family<ToolAvailability, ToolAvailabilityQuery>((ref, query) {
      final router = ref.watch(engineRouterProvider);
      final execClass = router.executionClassFor(
        query.sourceFormat,
        query.targetFormat,
        action: query.action,
      );
      if (!AppConfig.serverToolsEnabled) {
        return ToolAvailability(
          status: ToolAvailabilityStatus.available,
          executionClass: execClass,
        );
      }
      final serverStatus = ref.watch(serverStatusProvider);
      return ToolAvailability.compute(
        executionClass: execClass,
        serverStatus: serverStatus,
        classCPolicy: router.classCPolicy,
      );
    });

/// Convenience helper for computing availability of a [ToolExecutionClass]
/// directly from [serverStatusProvider].
final ProviderFamily<ToolAvailability, ToolExecutionClass>
executionClassAvailabilityProvider =
    Provider.family<ToolAvailability, ToolExecutionClass>((ref, execClass) {
      if (!AppConfig.serverToolsEnabled) {
        return ToolAvailability(
          status: ToolAvailabilityStatus.available,
          executionClass: execClass,
        );
      }
      final router = ref.watch(engineRouterProvider);
      final serverStatus = ref.watch(serverStatusProvider);
      return ToolAvailability.compute(
        executionClass: execClass,
        serverStatus: serverStatus,
        classCPolicy: router.classCPolicy,
      );
    });
