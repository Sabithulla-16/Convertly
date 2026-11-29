import 'package:flutter/foundation.dart';

@immutable
class FormatPair {
  const FormatPair({
    required this.source,
    required this.target,
    required this.converter,
    this.bestEffort = false,
    this.maxSizeMb,
  });

  final String source;
  final String target;
  final String converter;
  final bool bestEffort;
  final int? maxSizeMb;
}
