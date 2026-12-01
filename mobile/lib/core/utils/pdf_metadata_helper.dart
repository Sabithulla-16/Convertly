import 'dart:typed_data';

import 'package:convertly_mobile/core/errors/app_error.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:pdfrx/pdfrx.dart';

/// Reads lightweight PDF metadata (page count) locally without uploading.
abstract final class PdfMetadataHelper {
  /// Returns the page count of [file], or `null` if it cannot be determined.
  /// Throws [PdfPasswordError] if the PDF requires a password.
  static Future<int?> readPageCount(PickedFileInfo file) async {
    if (file.declaredExtension.toLowerCase() != 'pdf') return null;

    final builder = BytesBuilder(copy: false);
    await file.openStream().forEach(builder.add);
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) return null;

    try {
      final doc = await PdfDocument.openData(bytes);
      try {
        return doc.pages.length;
      } finally {
        await doc.dispose();
      }
    } on PdfPasswordException {
      throw const PdfPasswordError();
    } on Object catch (e) {
      if (e.toString().toLowerCase().contains('password')) {
        throw const PdfPasswordError();
      }
      return null;
    }
  }
}
