import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/data/repositories/fake_repositories.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FormatsService', () {
    late SharedPreferences prefs;
    late FormatsService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      service = FormatsService(
        repository: FakeFormatsRepository(
          catalog: const FormatsCatalog(
            totalPairs: 3,
            pairs: [
              FormatPair(source: 'png', target: 'jpg', converter: 'pillow'),
              FormatPair(source: 'png', target: 'webp', converter: 'pillow'),
              FormatPair(
                source: 'pptx',
                target: 'pdf',
                converter: 'libreoffice',
                bestEffort: true,
              ),
            ],
            bySource: {
              'png': ['jpg', 'webp'],
              'pptx': ['pdf'],
            },
          ),
        ),
        prefs: prefs,
      );
      await service.refresh();
    });

    test('targetsFor and isSupported query catalog accurately', () {
      if (AppConfig.serverToolsEnabled) {
        expect(service.targetsFor('PNG'), ['jpg', 'webp']);
        expect(service.isSupported('.png', 'JPG'), isTrue);
        expect(service.isSupported('png', 'docx'), isFalse);
        expect(service.isBestEffort('pptx', 'pdf'), isTrue);
        expect(service.isBestEffort('png', 'jpg'), isFalse);
      } else {
        expect(service.targetsFor('PNG'), containsAll(['jpg', 'webp']));
        expect(service.isSupported('.png', 'JPG'), isTrue);
        expect(service.isSupported('png', 'docx'), isFalse);
        expect(service.isSupported('pptx', 'pdf'), isFalse);
        expect(service.isBestEffort('png', 'jpg'), isFalse);
      }
    });

    test('categoryOf maps extensions to expected categories', () {
      expect(service.categoryOf('pdf'), FormatCategory.pdf);
      expect(service.categoryOf('webp'), FormatCategory.image);
      expect(service.categoryOf('docx'), FormatCategory.office);
      expect(service.categoryOf('yaml'), FormatCategory.data);
      expect(service.categoryOf('epub'), FormatCategory.text);
    });

    test(
      'limitsFor applies per-format limits and fallbacks accurately',
      () {
        expect(service.limitsFor('pptx'), 15 * 1024 * 1024);
        expect(
          service.limitsFor('png'),
          (AppConfig.serverToolsEnabled ? 50 : 30) * 1024 * 1024,
        );
      },
    );

    test('loadFromDisk restores cached formats when offline', () async {
      final offlineService = FormatsService(
        repository: FakeFormatsRepository(),
        prefs: prefs,
      );
      if (AppConfig.serverToolsEnabled) {
        expect(offlineService.hasCachedCatalog, isTrue);
      }
      final loaded = offlineService.loadFromDisk();
      expect(loaded, isNotNull);
      expect(offlineService.targetsFor('png'), containsAll(['jpg', 'webp']));
    });
  });
}
