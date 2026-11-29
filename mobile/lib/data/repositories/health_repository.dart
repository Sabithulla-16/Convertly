import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/data/dtos/health_dto.dart';
import 'package:convertly_mobile/domain/models/health_status.dart';
import 'package:dio/dio.dart';

// ignore: one_member_abstracts, repository interface for DI and test fakes
abstract interface class HealthRepository {
  Future<HealthStatus> checkHealth({CancelToken? cancelToken});
}

class ApiHealthRepository implements HealthRepository {
  const ApiHealthRepository(this._client);

  final ApiClient _client;

  @override
  Future<HealthStatus> checkHealth({CancelToken? cancelToken}) async {
    final response = await _client.get<Object?>(
      '/health',
      receiveTimeout: const Duration(seconds: 10),
      cancelToken: cancelToken,
    );
    return HealthDto.fromJson(response.data).toDomain();
  }
}
