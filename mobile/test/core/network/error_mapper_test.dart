import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RequestOptions reqOptions() => RequestOptions(
    path: '/jobs',
    headers: {'X-Request-ID': 'req-abc-123'},
  );

  group('ApiClient.mapDioException', () {
    test('maps timeouts to NetworkError', () {
      final err = DioException(
        requestOptions: reqOptions(),
        type: DioExceptionType.connectionTimeout,
      );
      expect(ApiClient.mapDioException(err), isA<NetworkError>());
    });

    test('maps 400/413/415/422 by code to ValidationError', () {
      for (final code in [400, 413, 415, 422]) {
        final err = DioException(
          requestOptions: reqOptions(),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: reqOptions(),
            statusCode: code,
            data: {'code': 'file_too_large', 'message': 'Raw server detail'},
          ),
        );
        final mapped = ApiClient.mapDioException(err);
        expect(mapped, isA<ValidationError>());
        expect(
          mapped.friendlyMessage,
          'This file exceeds the maximum allowed size.',
        );
      }
    });

    test(
      'falls back to safe generic message for unknown codes and raw string bodies',
      () {
        final unknownCodeErr = DioException(
          requestOptions: reqOptions(),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: reqOptions(),
            statusCode: 400,
            data: {
              'error': {
                'code': 'unexpected_internal_code',
                'message': 'Traceback (most recent call last): ...',
              },
            },
          ),
        );
        final mappedUnknown = ApiClient.mapDioException(unknownCodeErr);
        expect(mappedUnknown, isA<ValidationError>());
        expect(
          mappedUnknown.friendlyMessage,
          'This file or conversion option is not valid.',
        );

        final htmlBodyErr = DioException(
          requestOptions: reqOptions(),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: reqOptions(),
            statusCode: 503,
            data: '<html><body>503 Service Unavailable</body></html>',
          ),
        );
        final mappedHtml = ApiClient.mapDioException(htmlBodyErr);
        expect(mappedHtml, isA<ServerBusyError>());
        expect(mappedHtml.friendlyMessage, 'Server is busy right now.');
      },
    );

    test('maps 429 and 503 with Retry-After to ServerBusyError', () {
      final err = DioException(
        requestOptions: reqOptions(),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: reqOptions(),
          statusCode: 503,
          headers: Headers.fromMap({
            'retry-after': ['12'],
          }),
          data: {'message': 'Queue full'},
        ),
      );
      final mapped = ApiClient.mapDioException(err);
      expect(mapped, isA<ServerBusyError>());
      expect((mapped as ServerBusyError).retryAfterSeconds, 12);
    });

    test('maps 410 to ExpiredError', () {
      final err = DioException(
        requestOptions: reqOptions(),
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: reqOptions(), statusCode: 410),
      );
      expect(ApiClient.mapDioException(err), isA<ExpiredError>());
    });

    test('maps 500 to UnknownError with requestId', () {
      final err = DioException(
        requestOptions: reqOptions(),
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: reqOptions(), statusCode: 500),
      );
      final mapped = ApiClient.mapDioException(err);
      expect(mapped, isA<UnknownError>());
      expect((mapped as UnknownError).requestId, 'req-abc-123');
    });
  });
}
