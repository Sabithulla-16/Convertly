import 'dart:developer' as developer;

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:flutter/foundation.dart';

/// Defensive JSON parsing helpers that throw [ContractMismatchError] on schema drift.
abstract final class DtoParser {
  static Map<String, dynamic> requireMap(Object? raw, {String field = 'root'}) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    _fail(field, 'JSON object', raw);
  }

  static String requireString(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is String) {
      return value;
    }
    _fail(field, 'String', value);
  }

  static int requireInt(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is int) {
      return value;
    }
    _fail(field, 'int', value);
  }

  static List<dynamic> requireList(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is List<dynamic>) {
      return value;
    }
    _fail(field, 'List', value);
  }

  static Map<String, dynamic> requireNestedMap(
    Map<String, dynamic> json,
    String field,
  ) {
    final value = json[field];
    if (value is Map<String, dynamic>) {
      return value;
    }
    _fail(field, 'Map<String, dynamic>', value);
  }

  static String? optionalString(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is String) return value;
    _fail(field, 'String?', value);
  }

  static int? optionalInt(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is int) return value;
    _fail(field, 'int?', value);
  }

  static bool? optionalBool(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is bool) return value;
    _fail(field, 'bool?', value);
  }

  static DateTime requireDateTime(Map<String, dynamic> json, String field) {
    final raw = requireString(json, field);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      _fail(field, 'ISO-8601 DateTime', raw);
    }
    return parsed;
  }

  static DateTime? optionalDateTime(Map<String, dynamic> json, String field) {
    final raw = optionalString(json, field);
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      _fail(field, 'ISO-8601 DateTime?', raw);
    }
    return parsed;
  }

  static Never _fail(String field, String expected, Object? actual) {
    final actualDesc = '${actual.runtimeType}($actual)';
    if (!kReleaseMode) {
      developer.log(
        'Contract mismatch on "$field": expected $expected, got $actualDesc',
        name: 'DtoParser',
      );
    }
    throw ContractMismatchError(
      field: field,
      expected: expected,
      actual: actualDesc,
    );
  }
}
