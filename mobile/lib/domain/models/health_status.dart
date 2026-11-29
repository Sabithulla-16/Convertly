import 'package:flutter/foundation.dart';

@immutable
class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.appName,
    required this.version,
    required this.environment,
    required this.maxFileSizeMb,
    required this.fileTtlHours,
  });

  final String status;
  final String appName;
  final String version;
  final String environment;
  final int maxFileSizeMb;
  final int fileTtlHours;

  bool get isHealthy =>
      status.toLowerCase() == 'ok' || status.toLowerCase() == 'healthy';
}
