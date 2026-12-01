import 'dart:developer' as developer;

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/utils/request_id.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Configured Dio client with request-ID injection and typed error mapping.
class ApiClient {
  ApiClient({Dio? dio, String? baseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 30),
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
            ),
          ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.putIfAbsent('X-Request-ID', RequestIdGenerator.next);
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;

  Dio get raw => _dio;

  Future<Response<T>> get<T>(
    String path, {
    Duration? receiveTimeout,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _dio.get<T>(
        path,
        cancelToken: cancelToken,
        options: receiveTimeout != null
            ? Options(receiveTimeout: receiveTimeout)
            : null,
      );
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _dio.post<T>(
        path,
        data: data,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// Maps a [DioException] into a typed [AppError].
  static AppError mapDioException(DioException error) {
    final requestId =
        error.requestOptions.headers['X-Request-ID']?.toString() ?? 'unknown';

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError) {
      return const NetworkError();
    }

    final response = error.response;
    if (response == null) {
      return const NetworkError();
    }

    final statusCode = response.statusCode ?? 0;
    final body = response.data;
    String? serverCode;
    var resolvedRequestId = requestId;

    if (body is Map<String, dynamic>) {
      final errorObj = body['error'];
      final source = errorObj is Map<String, dynamic> ? errorObj : body;
      serverCode = source['code']?.toString();
      final bodyRequestId = source['request_id']?.toString();
      if (bodyRequestId != null && bodyRequestId.isNotEmpty) {
        resolvedRequestId = bodyRequestId;
      }
    }

    if (statusCode == 429 || statusCode == 503) {
      final retryHeader = response.headers.value('retry-after');
      final retrySeconds = int.tryParse(retryHeader ?? '') ?? 5;
      return ServerBusyError(
        retryAfterSeconds: retrySeconds > 0 ? retrySeconds : 5,
        friendlyMessage: _busyMessageForCode(serverCode),
      );
    }

    if (statusCode == 400 ||
        statusCode == 413 ||
        statusCode == 415 ||
        statusCode == 422) {
      return ValidationError(
        code: serverCode,
        friendlyMessage: _validationMessageForCode(serverCode, statusCode),
      );
    }

    if (statusCode == 410) {
      return const ExpiredError();
    }

    if (!kReleaseMode) {
      developer.log(
        'Unhandled HTTP $statusCode (requestId=$resolvedRequestId, code=$serverCode)',
        name: 'ApiClient',
      );
    }
    return UnknownError(requestId: resolvedRequestId);
  }

  static String _busyMessageForCode(String? code) {
    return switch (code?.toLowerCase()) {
      'rate_limited' || 'too_many_requests' =>
        'Too many requests right now. Please wait a moment.',
      'server_busy' ||
      'admission_rejected' ||
      'queue_full' => 'Server is busy right now.',
      _ => 'Server is busy right now.',
    };
  }

  static String _validationMessageForCode(String? code, int statusCode) {
    final mapped = switch (code?.toLowerCase()) {
      'file_too_large' ||
      'payload_too_large' => 'This file exceeds the maximum allowed size.',
      'unsupported_format' ||
      'unsupported_media_type' ||
      'unsupported_pair' => "We can't convert this file type yet.",
      'empty_file' => 'This file is empty.',
      'corrupt_file' ||
      'invalid_file' => "We couldn't read this file. It may be damaged.",
      'password_required' => 'This PDF needs a password.',
      'incorrect_password' ||
      'wrong_password' ||
      'invalid_password' => "That password isn't correct.",
      'invalid_page_range' => 'Enter pages like 1-3, 5, 8-10.',
      'too_many_files' => 'Too many files selected.',
      'total_size_exceeded' => 'Total file size exceeds the allowed limit.',
      'conversion_timeout' ||
      'out_of_memory' => 'This file is too complex to convert right now.',
      'job_interrupted' => 'The server restarted. Please try again.',
      _ => null,
    };
    if (mapped != null) return mapped;
    return switch (statusCode) {
      413 => 'This file exceeds the maximum allowed size.',
      415 => "We can't convert this file type yet.",
      _ => 'This file or conversion option is not valid.',
    };
  }
}
