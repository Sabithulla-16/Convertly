import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:flutter/foundation.dart';

@immutable
class FormatsCatalog {
  const FormatsCatalog({
    required this.totalPairs,
    required this.pairs,
    required this.bySource,
    this.isSnapshot = false,
  });

  final int totalPairs;
  final List<FormatPair> pairs;
  final Map<String, List<String>> bySource;

  /// True when loaded from the bundled offline matrix snapshot rather than
  /// live or cached `/formats`.
  final bool isSnapshot;
}
