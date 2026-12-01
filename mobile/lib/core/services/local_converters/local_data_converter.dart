import 'dart:convert';
import 'dart:io';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:csv/csv.dart';
import 'package:xml/xml.dart';
import 'package:yaml/yaml.dart';

/// Pure-Dart converter for structured data formats: JSON, CSV, XML, YAML/YML.
abstract final class LocalDataConverter {
  static const List<String> formats = ['csv', 'json', 'xml', 'yaml', 'yml'];

  static Future<LocalIsolateCompleted> convert(
    LocalIsolateRequest request,
    void Function(int currentItem, int totalItems, double fraction) onProgress,
  ) async {
    onProgress(0, 1, 0.1);
    final inputFile = File(request.inputPaths.first);
    final raw = await inputFile.readAsString();
    if (raw.trim().isEmpty) {
      throw const ValidationError(
        friendlyMessage: 'The selected file is empty.',
        nextAction: 'Choose a file with data and try again.',
      );
    }

    final parsed = _parse(raw, request.sourceFormat);
    onProgress(1, 1, 0.6);

    final encoded = _encode(parsed, request.targetFormat);
    final outFile = File(request.outputPath);
    await outFile.writeAsString(encoded, flush: true);
    onProgress(1, 1, 1);

    return LocalIsolateCompleted(
      outputPath: outFile.path,
      outputSizeBytes: await outFile.length(),
    );
  }

  static Object? _parse(String raw, String sourceFormat) {
    final src = sourceFormat.toLowerCase();
    try {
      switch (src) {
        case 'json':
          return jsonDecode(raw);
        case 'csv':
          return _csvToObjects(raw);
        case 'xml':
          final doc = XmlDocument.parse(raw);
          return _xmlElementToMap(doc.rootElement);
        case 'yaml':
        case 'yml':
          return _yamlToDart(loadYaml(raw));
        default:
          throw ValidationError(
            friendlyMessage: 'Unsupported data format: ${src.toUpperCase()}.',
          );
      }
    } on AppError {
      rethrow;
    } on Object {
      throw ValidationError(
        friendlyMessage:
            'Could not read the ${src.toUpperCase()} file. It may be malformed.',
        nextAction: 'Check the file syntax and try again.',
      );
    }
  }

  static String _encode(Object? data, String targetFormat) {
    final dst = targetFormat.toLowerCase();
    switch (dst) {
      case 'json':
        return const JsonEncoder.withIndent('  ').convert(data);
      case 'csv':
        return _objectsToCsv(data);
      case 'xml':
        final builder = XmlBuilder();
        builder.processing('xml', 'version="1.0" encoding="UTF-8"');
        _buildXml(builder, 'root', data);
        return builder.buildDocument().toXmlString(pretty: true);
      case 'yaml':
      case 'yml':
        return _toYaml(data);
      default:
        throw ValidationError(
          friendlyMessage: 'Unsupported target format: ${dst.toUpperCase()}.',
        );
    }
  }

  static List<Map<String, dynamic>> _csvToObjects(String raw) {
    final rows = csv.decode(raw);
    if (rows.isEmpty) return const [];
    final headers = rows.first.map((e) => e.toString().trim()).toList();
    if (rows.length == 1) {
      return [
        {for (final h in headers) h: ''},
      ];
    }
    final result = <Map<String, dynamic>>[];
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      final map = <String, dynamic>{};
      for (var c = 0; c < headers.length; c++) {
        final key = headers[c].isEmpty ? 'col_$c' : headers[c];
        map[key] = c < row.length ? row[c] : '';
      }
      result.add(map);
    }
    return result;
  }

  static String _objectsToCsv(Object? data) {
    final rows = <List<dynamic>>[];
    if (data is List) {
      if (data.isEmpty) return '';
      if (data.every((e) => e is Map)) {
        final keys = <String>{};
        for (final item in data) {
          for (final k in (item as Map).keys) {
            keys.add(k.toString());
          }
        }
        final headers = keys.toList();
        rows.add(headers);
        for (final item in data) {
          final map = item as Map;
          rows.add(headers.map((h) => map[h] ?? '').toList());
        }
      } else if (data.every((e) => e is List)) {
        for (final row in data) {
          rows.add(List<dynamic>.from(row as List));
        }
      } else {
        rows.add(['value']);
        for (final item in data) {
          rows.add([item]);
        }
      }
    } else if (data is Map) {
      // Unwrap single-root XML wrapper like {"root": {"item": [...]}}
      if (data.length == 1 && data.values.first is List) {
        return _objectsToCsv(data.values.first);
      }
      final headers = data.keys.map((e) => e.toString()).toList();
      rows
        ..add(headers)
        ..add(headers.map((h) => data[h] ?? '').toList());
    } else {
      rows
        ..add(['value'])
        ..add([data ?? '']);
    }
    return csv.encode(rows);
  }

  static Object? _yamlToDart(Object? value) {
    if (value is YamlMap) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): _yamlToDart(entry.value),
      };
    }
    if (value is YamlList) {
      return value.map(_yamlToDart).toList();
    }
    return value;
  }

  static Map<String, dynamic> _xmlElementToMap(XmlElement element) {
    final children = element.childElements.toList();
    if (children.isEmpty) {
      return {element.name.local: element.innerText.trim()};
    }
    final map = <String, dynamic>{};
    for (final child in children) {
      final name = child.name.local;
      final value = child.childElements.isEmpty
          ? child.innerText.trim()
          : _xmlElementToMap(child)[name];
      if (map.containsKey(name)) {
        final existing = map[name];
        if (existing is List) {
          existing.add(value);
        } else {
          map[name] = [existing, value];
        }
      } else {
        map[name] = value;
      }
    }
    return {element.name.local: map};
  }

  static void _buildXml(XmlBuilder builder, String tagName, Object? value) {
    final safeTag = _sanitizeXmlTag(tagName);
    if (value is Map) {
      builder.element(
        safeTag,
        nest: () {
          for (final entry in value.entries) {
            _buildXml(builder, entry.key.toString(), entry.value);
          }
        },
      );
    } else if (value is List) {
      builder.element(
        safeTag,
        nest: () {
          for (final item in value) {
            _buildXml(builder, 'item', item);
          }
        },
      );
    } else {
      builder.element(
        safeTag,
        nest: () => builder.text(value?.toString() ?? ''),
      );
    }
  }

  static String _sanitizeXmlTag(String raw) {
    final cleaned = raw.replaceAll(RegExp('[^A-Za-z0-9_.-]'), '_');
    if (cleaned.isEmpty || RegExp('^[0-9.-]').hasMatch(cleaned)) {
      return 'item_$cleaned';
    }
    return cleaned;
  }

  static String _toYaml(Object? value, [int indent = 0]) {
    final pad = '  ' * indent;
    if (value is Map) {
      if (value.isEmpty) return '{}';
      final buffer = StringBuffer();
      for (final entry in value.entries) {
        final v = entry.value;
        if (v is Map || v is List) {
          buffer
            ..writeln('$pad${entry.key}:')
            ..writeln(_toYaml(v, indent + 1));
        } else {
          buffer.writeln('$pad${entry.key}: ${_formatYamlScalar(v)}');
        }
      }
      return buffer.toString().trimRight();
    }
    if (value is List) {
      if (value.isEmpty) return '[]';
      final buffer = StringBuffer();
      for (final item in value) {
        if (item is Map && item.isNotEmpty) {
          final entries = item.entries.toList();
          final first = entries.first;
          if (first.value is Map || first.value is List) {
            buffer
              ..writeln('$pad- ${first.key}:')
              ..writeln(_toYaml(first.value, indent + 2));
          } else {
            buffer.writeln(
              '$pad- ${first.key}: ${_formatYamlScalar(first.value)}',
            );
          }
          for (var i = 1; i < entries.length; i++) {
            final e = entries[i];
            if (e.value is Map || e.value is List) {
              buffer
                ..writeln('$pad  ${e.key}:')
                ..writeln(_toYaml(e.value, indent + 2));
            } else {
              buffer.writeln(
                '$pad  ${e.key}: ${_formatYamlScalar(e.value)}',
              );
            }
          }
        } else {
          buffer.writeln('$pad- ${_formatYamlScalar(item)}');
        }
      }
      return buffer.toString().trimRight();
    }
    return '$pad${_formatYamlScalar(value)}';
  }

  static String _formatYamlScalar(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return value.toString();
    final s = value.toString();
    if (s.isEmpty ||
        s.contains(':') ||
        s.contains('#') ||
        s.contains('\n') ||
        s.startsWith('-') ||
        s.startsWith('{') ||
        s.startsWith('[')) {
      return jsonEncode(s);
    }
    return s;
  }
}
