import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/data/dtos/formats_dto.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:dio/dio.dart';

// ignore: one_member_abstracts, repository interface for DI and test fakes
abstract interface class FormatsRepository {
  Future<FormatsCatalog> fetchFormats({CancelToken? cancelToken});
}

class ApiFormatsRepository implements FormatsRepository {
  const ApiFormatsRepository(this._client);

  final ApiClient _client;

  @override
  Future<FormatsCatalog> fetchFormats({CancelToken? cancelToken}) async {
    final response = await _client.get<Object?>(
      '/formats',
      cancelToken: cancelToken,
    );
    return FormatsResponseDto.fromJson(response.data).toDomain();
  }
}
