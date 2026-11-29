import 'package:convertly_mobile/data/dtos/dto_parser.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';

/// DTO matching backend `GET /health` (`HealthResponse`).
class HealthDto {
  const HealthDto({
    required this.status,
    required this.appName,
    required this.version,
    required this.environment,
    required this.maxFileSizeMb,
    required this.fileTtlHours,
  });

  factory HealthDto.fromJson(Object? raw) {
    final json = DtoParser.requireMap(raw);
    return HealthDto(
      status: DtoParser.requireString(json, 'status'),
      appName: DtoParser.requireString(json, 'app_name'),
      version: DtoParser.requireString(json, 'version'),
      environment: DtoParser.requireString(json, 'environment'),
      maxFileSizeMb: DtoParser.requireInt(json, 'max_file_size_mb'),
      fileTtlHours: DtoParser.requireInt(json, 'file_ttl_hours'),
    );
  }

  final String status;
  final String appName;
  final String version;
  final String environment;
  final int maxFileSizeMb;
  final int fileTtlHours;

  HealthStatus toDomain() {
    return HealthStatus(
      status: status,
      appName: appName,
      version: version,
      environment: environment,
      maxFileSizeMb: maxFileSizeMb,
      fileTtlHours: fileTtlHours,
    );
  }
}
