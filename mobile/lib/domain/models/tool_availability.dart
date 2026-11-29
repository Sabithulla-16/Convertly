import 'package:convertly_mobile/core/services/server_status_service.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:flutter/foundation.dart';

/// Availability status for a conversion tool or format pair.
enum ToolAvailabilityStatus {
  available,
  serverConnecting,
  needsInternet,
}

/// Computed availability for a tool based on its execution class and server state.
@immutable
class ToolAvailability {
  const ToolAvailability({
    required this.status,
    required this.executionClass,
    this.statusNote,
  });

  factory ToolAvailability.compute({
    required ToolExecutionClass executionClass,
    required ServerStatusState serverStatus,
    ClassCPolicy classCPolicy = ClassCPolicy.preferLocal,
  }) {
    final runsLocally = switch (executionClass) {
      ToolExecutionClass.local => true,
      ToolExecutionClass.serverOnly => false,
      ToolExecutionClass.localWithCaveat =>
        classCPolicy != ClassCPolicy.preferServer,
    };

    if (runsLocally) {
      return ToolAvailability(
        status: ToolAvailabilityStatus.available,
        executionClass: executionClass,
      );
    }

    return switch (serverStatus) {
      ServerReady() => ToolAvailability(
        status: ToolAvailabilityStatus.available,
        executionClass: executionClass,
      ),
      ServerChecking() || ServerWaking() => ToolAvailability(
        status: ToolAvailabilityStatus.serverConnecting,
        executionClass: executionClass,
        statusNote: 'Server starting',
      ),
      ServerOffline() || ServerUnreachable() => ToolAvailability(
        status: ToolAvailabilityStatus.needsInternet,
        executionClass: executionClass,
        statusNote: 'Needs internet',
      ),
    };
  }

  final ToolAvailabilityStatus status;
  final ToolExecutionClass executionClass;
  final String? statusNote;

  bool get isEnabled => status != ToolAvailabilityStatus.needsInternet;
  bool get isLocked => status == ToolAvailabilityStatus.needsInternet;
  bool get isServerConnecting =>
      status == ToolAvailabilityStatus.serverConnecting;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ToolAvailability &&
        other.status == status &&
        other.executionClass == executionClass &&
        other.statusNote == statusNote;
  }

  @override
  int get hashCode => Object.hash(status, executionClass, statusNote);
}
