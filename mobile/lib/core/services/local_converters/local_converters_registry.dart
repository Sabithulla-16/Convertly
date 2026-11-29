import 'package:convertly_mobile/core/services/local_converters/local_data_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_document_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_image_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_images_to_pdf_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_export_converter.dart';
import 'package:convertly_mobile/core/services/local_converters/local_pdf_ops_converter.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';

/// Builds the complete map of on-device [LocalConversionHandler]s keyed by
/// `LocalToolCapability.key`.
abstract final class LocalConvertersRegistry {
  static const List<String> _rasterFormats = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'tiff',
    'ico',
  ];

  static Map<String, LocalConversionHandler> buildHandlers() {
    final handlers = <String, LocalConversionHandler>{};

    // (a) Data formats: JSON, CSV, XML, YAML, YML
    for (final src in LocalDataConverter.formats) {
      for (final dst in LocalDataConverter.formats) {
        if (src == dst) continue;
        handlers['$src->$dst'] = LocalDataConverter.convert;
      }
    }

    // (b) Images & options + (c) Images -> PDF
    for (final src in _rasterFormats) {
      for (final dst in _rasterFormats) {
        if (src == dst || dst == 'webp') continue;
        handlers['$src->$dst'] = LocalImageConverter.convert;
      }
      handlers['$src->pdf'] = LocalImagesToPdfConverter.convert;
    }

    // (d) & (e) PDF merge, split, extract, rotate, protect, unlock
    handlers['op:merge:pdf->pdf'] = LocalPdfOpsConverter.merge;
    handlers['op:split:pdf->zip'] = LocalPdfOpsConverter.split;
    handlers['op:extract:pdf->pdf'] = LocalPdfOpsConverter.extract;
    handlers['op:rotate:pdf->pdf'] = LocalPdfOpsConverter.rotate;
    handlers['op:protect:pdf->pdf'] = LocalPdfOpsConverter.protect;
    handlers['op:unlock:pdf->pdf'] = LocalPdfOpsConverter.unlock;

    // (f) PDF to images and PDF to TXT
    handlers['op:images:pdf->jpg'] = LocalPdfExportConverter.pdfToImages;
    handlers['op:images:pdf->png'] = LocalPdfExportConverter.pdfToImages;
    handlers['pdf->txt'] = LocalPdfExportConverter.pdfToTxt;

    // (g) XLSX<>CSV, Markdown->HTML, TXT/HTML->PDF
    handlers['xlsx->csv'] = LocalDocumentConverter.xlsxToCsv;
    handlers['csv->xlsx'] = LocalDocumentConverter.csvToXlsx;
    handlers['md->html'] = LocalDocumentConverter.markdownToHtml;
    handlers['txt->pdf'] = LocalDocumentConverter.txtToPdf;
    handlers['html->pdf'] = LocalDocumentConverter.htmlToPdf;

    return Map.unmodifiable(handlers);
  }
}
