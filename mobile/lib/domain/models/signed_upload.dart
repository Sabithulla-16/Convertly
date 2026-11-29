import 'package:flutter/foundation.dart';

@immutable
class SignedUpload {
  const SignedUpload({
    required this.uploadUrl,
    required this.objectPath,
    required this.bucket,
    required this.sanitizedFilename,
    required this.sourceFormat,
    required this.expiresInSeconds,
    this.token,
  });

  final String uploadUrl;
  final String? token;
  final String objectPath;
  final String bucket;
  final String sanitizedFilename;
  final String sourceFormat;
  final int expiresInSeconds;
}
