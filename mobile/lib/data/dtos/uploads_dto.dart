import 'package:convertly_mobile/data/dtos/dto_parser.dart';
import 'package:convertly_mobile/domain/models/signed_upload.dart';

/// Request DTO matching backend `POST /uploads/sign` (`SignUploadRequest`).
class SignUploadRequestDto {
  const SignUploadRequestDto({
    required this.filename,
    required this.sizeBytes,
  });

  final String filename;
  final int sizeBytes;

  Map<String, dynamic> toJson() => {
    'filename': filename,
    'size_bytes': sizeBytes,
  };
}

/// Response DTO matching backend `POST /uploads/sign` (`SignUploadResponse`).
class SignUploadResponseDto {
  const SignUploadResponseDto({
    required this.uploadUrl,
    required this.objectPath,
    required this.bucket,
    required this.sanitizedFilename,
    required this.sourceFormat,
    required this.expiresInSeconds,
    this.token,
  });

  factory SignUploadResponseDto.fromJson(Object? raw) {
    final json = DtoParser.requireMap(raw);
    return SignUploadResponseDto(
      uploadUrl: DtoParser.requireString(json, 'upload_url'),
      token: DtoParser.optionalString(json, 'token'),
      objectPath: DtoParser.requireString(json, 'object_path'),
      bucket: DtoParser.requireString(json, 'bucket'),
      sanitizedFilename: DtoParser.requireString(json, 'sanitized_filename'),
      sourceFormat: DtoParser.requireString(json, 'source_format'),
      expiresInSeconds: DtoParser.requireInt(json, 'expires_in_seconds'),
    );
  }

  final String uploadUrl;
  final String? token;
  final String objectPath;
  final String bucket;
  final String sanitizedFilename;
  final String sourceFormat;
  final int expiresInSeconds;

  SignedUpload toDomain() {
    return SignedUpload(
      uploadUrl: uploadUrl,
      token: token,
      objectPath: objectPath,
      bucket: bucket,
      sanitizedFilename: sanitizedFilename,
      sourceFormat: sourceFormat.toLowerCase(),
      expiresInSeconds: expiresInSeconds,
    );
  }
}
