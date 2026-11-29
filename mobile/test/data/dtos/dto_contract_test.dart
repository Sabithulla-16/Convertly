import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/data/dtos/formats_dto.dart';
import 'package:convertly_mobile/data/dtos/health_dto.dart';
import 'package:convertly_mobile/data/dtos/jobs_dto.dart';
import 'package:convertly_mobile/data/dtos/uploads_dto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DTO contract validation', () {
    test('parses valid HealthDto', () {
      final dto = HealthDto.fromJson({
        'status': 'ok',
        'app_name': 'Convertly',
        'version': '1.0.0',
        'environment': 'development',
        'max_file_size_mb': 50,
        'file_ttl_hours': 24,
      });
      expect(dto.toDomain().isHealthy, isTrue);
      expect(dto.maxFileSizeMb, 50);
    });

    test('throws ContractMismatchError when HealthDto field is wrong type', () {
      expect(
        () => HealthDto.fromJson({
          'status': 'ok',
          'app_name': 'Convertly',
          'version': '1.0.0',
          'environment': 'development',
          'max_file_size_mb': '50',
          'file_ttl_hours': 24,
        }),
        throwsA(
          isA<ContractMismatchError>().having(
            (e) => e.field,
            'field',
            'max_file_size_mb',
          ),
        ),
      );
    });

    test('parses FormatsResponseDto with optional best_effort omitted', () {
      final dto = FormatsResponseDto.fromJson({
        'total_pairs': 1,
        'pairs': [
          {'source': 'png', 'target': 'jpg', 'converter': 'pillow'},
        ],
        'by_source': {
          'png': ['jpg'],
        },
      });
      final domain = dto.toDomain();
      expect(domain.totalPairs, 1);
      expect(domain.pairs.first.bestEffort, isFalse);
    });

    test('parses SignUploadResponseDto and throws on missing upload_url', () {
      expect(
        () => SignUploadResponseDto.fromJson({'object_path': 'a/b'}),
        throwsA(
          isA<ContractMismatchError>().having(
            (e) => e.field,
            'field',
            'upload_url',
          ),
        ),
      );
    });

    test('throws ContractMismatchError on unknown JobResponseDto status', () {
      final dto = JobResponseDto.fromJson({
        'id': '123',
        'status': 'mystery_status',
        'input_path': 'in/a.png',
        'source_format': 'png',
        'target_format': 'jpg',
        'original_filename': 'a.png',
        'size_bytes': 100,
        'created_at': '2026-11-29T10:00:00Z',
        'expires_at': '2026-11-30T10:00:00Z',
      });
      expect(
        dto.toDomain,
        throwsA(
          isA<ContractMismatchError>().having(
            (e) => e.field,
            'field',
            'status',
          ),
        ),
      );
    });
  });
}
