import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:flutter/foundation.dart';

@immutable
class FormatsCatalog {
  const FormatsCatalog({
    required this.totalPairs,
    required this.pairs,
    required this.bySource,
  });

  final int totalPairs;
  final List<FormatPair> pairs;
  final Map<String, List<String>> bySource;
}
