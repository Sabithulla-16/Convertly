import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/data/dtos/dto_parser.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';

/// DTO matching backend `GET /formats` (`FormatsResponse`).
class FormatsResponseDto {
  const FormatsResponseDto({
    required this.totalPairs,
    required this.pairs,
    required this.bySource,
  });

  factory FormatsResponseDto.fromJson(Object? raw) {
    final json = DtoParser.requireMap(raw);
    final totalPairs = DtoParser.requireInt(json, 'total_pairs');
    final rawPairs = DtoParser.requireList(json, 'pairs');
    final pairs = <FormatPairDto>[];
    for (var i = 0; i < rawPairs.length; i++) {
      final item = DtoParser.requireMap(rawPairs[i], field: 'pairs[$i]');
      pairs.add(FormatPairDto.fromJson(item));
    }

    final rawBySource = DtoParser.requireNestedMap(json, 'by_source');
    final bySource = <String, List<String>>{};
    for (final entry in rawBySource.entries) {
      final list = entry.value;
      if (list is! List<dynamic>) {
        throw ContractMismatchError(
          field: 'by_source.${entry.key}',
          expected: 'List<String>',
          actual: '${list.runtimeType}($list)',
        );
      }
      bySource[entry.key] = list.map((e) {
        if (e is! String) {
          throw ContractMismatchError(
            field: 'by_source.${entry.key}[]',
            expected: 'String',
            actual: '${e.runtimeType}($e)',
          );
        }
        return e;
      }).toList();
    }

    return FormatsResponseDto(
      totalPairs: totalPairs,
      pairs: pairs,
      bySource: bySource,
    );
  }

  final int totalPairs;
  final List<FormatPairDto> pairs;
  final Map<String, List<String>> bySource;

  Map<String, dynamic> toJson() => {
    'total_pairs': totalPairs,
    'pairs': pairs.map((e) => e.toJson()).toList(),
    'by_source': bySource,
  };

  FormatsCatalog toDomain() {
    return FormatsCatalog(
      totalPairs: totalPairs,
      pairs: pairs.map((p) => p.toDomain()).toList(),
      bySource: bySource,
    );
  }
}

class FormatPairDto {
  const FormatPairDto({
    required this.source,
    required this.target,
    required this.converter,
    this.bestEffort,
    this.maxSizeMb,
  });

  factory FormatPairDto.fromJson(Map<String, dynamic> json) {
    return FormatPairDto(
      source: DtoParser.requireString(json, 'source'),
      target: DtoParser.requireString(json, 'target'),
      converter: DtoParser.requireString(json, 'converter'),
      // Optional fields: real backend currently omits these.
      bestEffort: DtoParser.optionalBool(json, 'best_effort'),
      maxSizeMb: DtoParser.optionalInt(json, 'max_size_mb'),
    );
  }

  final String source;
  final String target;
  final String converter;
  final bool? bestEffort;
  final int? maxSizeMb;

  Map<String, dynamic> toJson() => {
    'source': source,
    'target': target,
    'converter': converter,
    if (bestEffort != null) 'best_effort': bestEffort,
    if (maxSizeMb != null) 'max_size_mb': maxSizeMb,
  };

  FormatPair toDomain() {
    return FormatPair(
      source: source.toLowerCase(),
      target: target.toLowerCase(),
      converter: converter,
      bestEffort: bestEffort ?? false,
      maxSizeMb: maxSizeMb,
    );
  }
}
