/// Single source of truth for in-app Privacy Policy, Terms of Use, and About Convertly copy.
/// Matches `docs/convertly-legal-content.md` verbatim.
class LegalSection {
  const LegalSection({
    this.heading,
    this.paragraphs = const [],
  });

  final String? heading;
  final List<String> paragraphs;
}

abstract final class LegalContent {
  static const String developerName = 'Sabithulla';
  static const String supportEmail = 'sabithullasharieff16@gmail.com';
  static const String effectiveDate = '1 December 2026';
  static const String governingLaw =
      'the laws of India, with the courts at Chennai, Tamil Nadu having jurisdiction';

  static const String aboutTitle = 'About Convertly';
  static const String aboutAppName = 'Convertly';
  static const String aboutTagline = 'Universal File Converter';
  static const List<LegalSection> aboutSections = [
    LegalSection(
      paragraphs: [
        'Convertly converts supported file types and scans documents directly on your device. It works offline with no account and no file uploads.',
      ],
    ),
    LegalSection(
      heading: 'How it works',
      paragraphs: [
        '1. You choose a file or photo on your device, or scan pages with your camera.',
        '2. Convertly processes the conversion or scan locally on your device.',
        '3. Converted files and scans are saved into the Convertly folder on your device (Downloads/Convertly on Android, Files > Convertly on iOS). Your original file is never changed.',
      ],
    ),
    LegalSection(
      heading: 'Contact',
      paragraphs: [
        supportEmail,
        'Made by $developerName.',
      ],
    ),
  ];

  static const String privacyTitle = 'Privacy';
  static const String privacyHeader = 'Convertly Privacy Policy';
  static const String privacySubtitle = 'Effective date: $effectiveDate';
  static const List<LegalSection> privacySections = [
    LegalSection(
      paragraphs: [
        'This policy explains how Convertly handles your files and information. In short: all conversions and document scans happen entirely on your device, we have no server and no account system, and we do not collect, sell, or share any data.',
      ],
    ),
    LegalSection(
      heading: '1. Who we are',
      paragraphs: [
        'Convertly is provided by $developerName. You can contact us at $supportEmail.',
      ],
    ),
    LegalSection(
      heading: '2. On-device processing only',
      paragraphs: [
        'Every file conversion and every Document Scanner capture is processed locally on your device. Your files are never uploaded anywhere. The release app has no internet permission and makes no network requests.',
        'Passwords you enter for Protect PDF or Unlock PDF are used in memory only to perform that operation and are never stored or logged.',
      ],
    ),
    LegalSection(
      heading: '3. Data stored on your device',
      paragraphs: [
        '• Preferences: your theme choice and haptic feedback setting.',
        '• Recent scans list: file names, page counts, sizes, dates, and cached first-page thumbnails for scans you create in the Document Scanner.',
        '• Temporary files: intermediate files created while converting or scanning, which are deleted automatically.',
        '• Saved outputs: converted files and exported scans you save into the Convertly folder (Downloads/Convertly on Android, Files > Convertly on iOS).',
      ],
    ),
    LegalSection(
      heading: '4. What we do not do',
      paragraphs: [
        '• We do not collect, sell, or share your personal data or files.',
        '• We do not require an account or collect your name, email address, or phone number.',
        '• The app contains no analytics, advertising, or crash-reporting SDKs.',
      ],
    ),
    LegalSection(
      heading: '5. Permissions',
      paragraphs: [
        '• Camera: used only when you open the Document Scanner to capture pages on your device.',
        '• Photos and file access: used only to let you select the files or photos you want to convert or scan. On Android 9 and older, storage permission is requested only to save your outputs into Downloads/Convertly.',
      ],
    ),
    LegalSection(
      heading: '6. Removing your data',
      paragraphs: [
        'You can remove individual entries from Recent Scans in the app at any time. Uninstalling Convertly deletes all app data, preferences, recent scan records, and temporary caches. Files you already saved into Downloads/Convertly (or shared elsewhere) remain on your device until you delete them.',
      ],
    ),
    LegalSection(
      heading: '7. Children',
      paragraphs: [
        'Convertly is a general-purpose utility and does not knowingly collect personal information from children or anyone else.',
      ],
    ),
    LegalSection(
      heading: '8. Changes to this policy',
      paragraphs: [
        'We may update this policy in future versions of the app. The effective date above shows the latest version.',
      ],
    ),
    LegalSection(
      heading: '9. Contact',
      paragraphs: [
        'Questions about this policy: $developerName ($supportEmail)',
      ],
    ),
  ];

  static const String termsTitle = 'Terms of Use';
  static const String termsHeader = 'Convertly Terms of Use';
  static const String termsSubtitle = 'Effective date: $effectiveDate';
  static const List<LegalSection> termsSections = [
    LegalSection(
      paragraphs: [
        'By using Convertly you agree to these terms. If you do not agree, please do not use the app.',
      ],
    ),
    LegalSection(
      heading: '1. The app',
      paragraphs: [
        'Convertly is provided free of charge as an offline, on-device file converter and document scanner. We may update, change, or discontinue features in future releases.',
      ],
    ),
    LegalSection(
      heading: '2. Your files and your rights',
      paragraphs: [
        "You keep all rights to your files. You confirm that you own the files you process or have permission to convert and scan them, and that doing so does not violate any law or anyone else's rights.",
      ],
    ),
    LegalSection(
      heading: '3. Acceptable use',
      paragraphs: [
        'You agree not to use Convertly for unlawful purposes or to process content you do not have the right to handle.',
      ],
    ),
    LegalSection(
      heading: '4. Limits and device resources',
      paragraphs: [
        'Supported file sizes, page counts, and image counts depend on your device hardware and the app limits shown in Convertly. Very large or damaged files may fail to convert on your device.',
      ],
    ),
    LegalSection(
      heading: '5. Conversion quality',
      paragraphs: [
        'Convertly aims to produce accurate results, but converted output may differ from the original file (for example, fonts, spacing, or page layout may change). Always check the converted result before relying on it.',
      ],
    ),
    LegalSection(
      heading: '6. No backup or recovery',
      paragraphs: [
        'Convertly is a utility tool, not a backup or storage service. You are responsible for keeping copies of your important files and managing the files saved in your device storage.',
      ],
    ),
    LegalSection(
      heading: '7. No warranty',
      paragraphs: [
        'Convertly is provided "as is" and "as available", without warranties of any kind, to the extent allowed by law.',
      ],
    ),
    LegalSection(
      heading: '8. Limitation of liability',
      paragraphs: [
        'To the extent allowed by law, $developerName is not liable for any indirect or consequential loss, or for any loss of data, files, profits, or business arising from your use of Convertly. Nothing in these terms limits liability that cannot be limited by law.',
      ],
    ),
    LegalSection(
      heading: '9. Privacy',
      paragraphs: [
        'How Convertly handles your files and permissions is described in the Privacy Policy.',
      ],
    ),
    LegalSection(
      heading: '10. Changes',
      paragraphs: [
        'We may update these terms. Continuing to use the app after an update means you accept the updated terms. The effective date above shows the latest version.',
      ],
    ),
    LegalSection(
      heading: '11. Governing law',
      paragraphs: [
        'These terms are governed by $governingLaw.',
      ],
    ),
    LegalSection(
      heading: '12. Contact',
      paragraphs: [
        '$developerName — $supportEmail',
      ],
    ),
  ];
}
