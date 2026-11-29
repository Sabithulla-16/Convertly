import 'dart:convert';
import 'dart:typed_data';

import 'package:convertly_mobile/core/network/api_client.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/data/repositories/formats_repository.dart';
import 'package:convertly_mobile/data/repositories/health_repository.dart';
import 'package:convertly_mobile/data/repositories/jobs_repository.dart';
import 'package:convertly_mobile/data/repositories/upload_repository.dart';
import 'package:convertly_mobile/domain/state/conversion_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Builds a minimal valid 1-page PDF with accurate byte offsets for pikepdf.
Uint8List _buildMinimalPdf() {
  const header = '%PDF-1.4\n';
  const obj1 = '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n';
  const obj2 = '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n';
  const obj3 =
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >>\nendobj\n';

  const offset1 = header.length;
  const offset2 = offset1 + obj1.length;
  const offset3 = offset2 + obj2.length;
  const xrefOffset = offset3 + obj3.length;

  final xref =
      'xref\n'
      '0 4\n'
      '0000000000 65535 f \n'
      '${offset1.toString().padLeft(10, '0')} 00000 n \n'
      '${offset2.toString().padLeft(10, '0')} 00000 n \n'
      '${offset3.toString().padLeft(10, '0')} 00000 n \n'
      'trailer\n'
      '<< /Size 4 /Root 1 0 R >>\n'
      'startxref\n'
      '$xrefOffset\n'
      '%%EOF\n';

  return Uint8List.fromList(utf8.encode('$header$obj1$obj2$obj3$xref'));
}

/// 1x1 transparent PNG.
final Uint8List _minimalPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  late ApiClient apiClient;
  late HealthRepository healthRepo;
  late FormatsRepository formatsRepo;
  late UploadRepository uploadRepo;
  late JobsRepository jobsRepo;
  late FormatsService formatsService;
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    apiClient = ApiClient(baseUrl: baseUrl);
    healthRepo = ApiHealthRepository(apiClient);
    formatsRepo = ApiFormatsRepository(apiClient);
    uploadRepo = ApiUploadRepository(apiClient);
    jobsRepo = ApiJobsRepository(apiClient);
    formatsService = FormatsService(repository: formatsRepo, prefs: prefs);
    await formatsService.refresh();
  });

  Future<ConversionDone> runAndWait(
    List<ConversionInput> inputs, {
    Map<String, dynamic> extraOptions = const {},
  }) async {
    final controller = ConversionController(
      healthRepository: healthRepo,
      formatsService: formatsService,
      uploadRepository: uploadRepo,
      jobsRepository: jobsRepo,
      prefs: prefs,
    );
    try {
      await controller.startMultiFileConversion(
        inputs,
        extraOptions: extraOptions,
      );
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(deadline)) {
        final s = controller.state;
        if (s is ConversionDone) return s;
        if (s is ConversionFailed) {
          fail(
            'Job failed: ${s.error.friendlyMessage} (${s.error.nextAction})',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      fail('Timed out waiting for job; last state=${controller.state}');
    } finally {
      controller.dispose();
    }
  }

  test('local backend: merge two PDFs', () async {
    final pdf = _buildMinimalPdf();
    final done = await runAndWait(
      [
        ConversionInput(
          filename: 'one.pdf',
          sizeBytes: pdf.length,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => Stream.value(pdf),
        ),
        ConversionInput(
          filename: 'two.pdf',
          sizeBytes: pdf.length,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => Stream.value(pdf),
        ),
      ],
      extraOptions: const {'action': 'merge'},
    );
    expect(done.job.downloadUrl, isNotNull);
  });

  test('local backend: split PDF with range', () async {
    final pdf = _buildMinimalPdf();
    final done = await runAndWait(
      [
        ConversionInput(
          filename: 'split.pdf',
          sizeBytes: pdf.length,
          sourceFormat: 'pdf',
          targetFormat: 'zip',
          contentType: 'application/pdf',
          openStream: () => Stream.value(pdf),
        ),
      ],
      extraOptions: const {
        'action': 'split',
        'ranges': ['1'],
      },
    );
    expect(done.job.downloadUrl, isNotNull);
  });

  test('local backend: rotate PDF', () async {
    final pdf = _buildMinimalPdf();
    final done = await runAndWait(
      [
        ConversionInput(
          filename: 'rotate.pdf',
          sizeBytes: pdf.length,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => Stream.value(pdf),
        ),
      ],
      extraOptions: const {'action': 'rotate', 'angle': 90},
    );
    expect(done.job.downloadUrl, isNotNull);
  });

  test('local backend: compress PDF', () async {
    final pdf = _buildMinimalPdf();
    final done = await runAndWait(
      [
        ConversionInput(
          filename: 'compress.pdf',
          sizeBytes: pdf.length,
          sourceFormat: 'pdf',
          targetFormat: 'pdf',
          contentType: 'application/pdf',
          openStream: () => Stream.value(pdf),
        ),
      ],
      extraOptions: const {'action': 'compress', 'preset': 'ebook'},
    );
    expect(done.job.downloadUrl, isNotNull);
  });

  test('local backend: images to PDF', () async {
    final done = await runAndWait([
      ConversionInput(
        filename: 'a.png',
        sizeBytes: _minimalPng.length,
        sourceFormat: 'png',
        targetFormat: 'pdf',
        contentType: 'image/png',
        openStream: () => Stream.value(_minimalPng),
      ),
      ConversionInput(
        filename: 'b.png',
        sizeBytes: _minimalPng.length,
        sourceFormat: 'png',
        targetFormat: 'pdf',
        contentType: 'image/png',
        openStream: () => Stream.value(_minimalPng),
      ),
    ]);
    expect(done.job.downloadUrl, isNotNull);
  });
}
