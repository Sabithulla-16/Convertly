import 'package:flutter/foundation.dart';

/// Metadata for a locally saved scan displayed in Scanner Home's Recent Scans.
@immutable
class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.name,
    required this.format,
    required this.pageCount,
    required this.sizeBytes,
    required this.createdAt,
    required this.uri,
    required this.displayLocation,
    this.thumbnailPath,
  });

  factory ScanRecord.fromJson(Map<String, dynamic> json) {
    return ScanRecord(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Scan',
      format: json['format'] as String? ?? 'pdf',
      pageCount: (json['pageCount'] as num?)?.toInt() ?? 1,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      uri: json['uri'] as String? ?? '',
      displayLocation:
          json['displayLocation'] as String? ?? 'Downloads/Convertly',
      thumbnailPath: json['thumbnailPath'] as String?,
    );
  }

  final String id;
  final String name;
  final String format;
  final int pageCount;
  final int sizeBytes;
  final DateTime createdAt;
  final String uri;
  final String displayLocation;
  final String? thumbnailPath;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'format': format,
    'pageCount': pageCount,
    'sizeBytes': sizeBytes,
    'createdAt': createdAt.toIso8601String(),
    'uri': uri,
    'displayLocation': displayLocation,
    if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
  };
}
