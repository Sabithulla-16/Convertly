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
  static const String developerName = '[DEVELOPER NAME]';
  static const String supportEmail = '[SUPPORT EMAIL]';
  static const String effectiveDate = '[EFFECTIVE DATE]';
  static const String governingLaw = '[GOVERNING LAW]';
  static const String websiteUrl = '[WEBSITE URL]';

  static const String aboutTitle = 'About Convertly';
  static const String aboutAppName = 'Convertly';
  static const String aboutTagline = 'Universal File Converter';
  static const List<LegalSection> aboutSections = [
    LegalSection(
      paragraphs: [
        'Convertly converts files from one format to another. Pick a file, choose the output format, and download the result. It supports documents, spreadsheets, presentations, PDFs, images, text formats and data files.',
      ],
    ),
    LegalSection(
      heading: 'How it works',
      paragraphs: [
        '1. You choose a file on your device.',
        '2. The file is uploaded securely to our conversion service.',
        '3. The service converts it and prepares a download link.',
        '4. You download the result. Converted files are saved in the Convertly folder on your device (Downloads/Convertly on Android, Files > Convertly on iOS). Your original file is never changed.',
        '5. Document Scanner: scans are processed entirely on your device using your camera or selected photos, are never uploaded, and are saved only where you save them.',
      ],
    ),
    LegalSection(
      heading: 'Good to know',
      paragraphs: [
        '• Files and results are deleted automatically about 24 hours after upload.',
        '• No account or sign-in is needed.',
        '• Some conversions, such as PDF to Word or PowerPoint to Word, are approximate. Complex layouts may look different.',
        '• The service runs on shared infrastructure, so it may take up to a minute to wake up after a period of inactivity.',
      ],
    ),
    LegalSection(
      heading: 'Contact',
      paragraphs: [
        supportEmail,
        websiteUrl,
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
        'This policy explains what information Convertly handles and why. In short: we convert your files, we keep them only briefly, and we do not require an account, sell your data, or show ads.',
      ],
    ),
    LegalSection(
      heading: '1. Who we are',
      paragraphs: [
        'Convertly is provided by $developerName. You can contact us at $supportEmail.',
      ],
    ),
    LegalSection(
      heading: '2. What we handle',
      paragraphs: [
        'Your files. When you convert a file, the file is uploaded to our storage so it can be converted. This includes the contents of the file and its name, size and format. The converted result is also stored so you can download it.',
        'Job information. For each conversion we keep a short record with the file name, source and target format, size, status and timestamps.',
        'Passwords. If you use Protect PDF or Unlock PDF, the password you enter is sent to our server only to perform that operation. It is kept in memory for the duration of the job and is not saved to storage, databases or logs.',
        'Technical data for abuse prevention. To limit abuse, we apply rate limits using a one-way hashed form of your IP address. We do not store your raw IP address in our job records. Our hosting provider may keep standard server logs, which can include IP addresses, for security and operations.',
        'Data kept on your device. The app stores your preferences (theme, haptic feedback), a cached list of supported formats, the identifier of a conversion in progress so it can resume after the app closes, and your recent scans list (file names, page counts, sizes, timestamps, and first-page thumbnails) stored on your device only, never uploaded, and deleted when you remove items or uninstall the app. Converted files you save are stored in the Convertly folder on your device (Downloads/Convertly on Android, Files > Convertly on iOS).',
      ],
    ),
    LegalSection(
      heading: '3. What we do not do',
      paragraphs: [
        '• We do not require an account or collect your name, email or phone number to convert files.',
        '• We do not sell your data.',
        '• We do not use your files for advertising, profiling or training models.',
        '• The app does not contain advertising or analytics tools.',
      ],
    ),
    LegalSection(
      heading: '4. How long we keep your files',
      paragraphs: [
        'Uploaded files and converted results are deleted automatically about 24 hours after upload. Because deletion runs on a schedule, it may take slightly longer in rare cases. The job record is marked expired at the same time. Download your result before it expires, as we cannot recover deleted files.',
      ],
    ),
    LegalSection(
      heading: '5. How we protect your data',
      paragraphs: [
        'Files travel over encrypted connections (HTTPS). They are kept in private storage that is not publicly listed, and download links are temporary and signed. Conversions run in isolated processes with time and memory limits. No method of transmission or storage is completely secure, so avoid uploading files you cannot risk sharing with a third-party service.',
      ],
    ),
    LegalSection(
      heading: '6. Service providers',
      paragraphs: [
        'We use third-party services to run Convertly:',
        '• A cloud hosting provider to run the conversion service.',
        '• A database and file storage provider to hold files and job records temporarily.',
        'These providers process data on our behalf only to operate the service.',
      ],
    ),
    LegalSection(
      heading: '7. Permissions',
      paragraphs: [
        '• Camera: used only when you open the Document Scanner. Scanned pages are processed on your device, are not uploaded, and are saved only where you save them.',
        '• Files and photos: used only to let you choose the files or photos you want to convert or scan. The app reads only what you select.',
        '• Network: needed to upload files and download results for server-side conversions.',
      ],
    ),
    LegalSection(
      heading: '8. Your choices',
      paragraphs: [
        'You can stop using the app at any time. You can delete the app to remove local data. If you want a file removed before the 24-hour period ends, contact us at $supportEmail with the file name and the approximate time of upload.',
      ],
    ),
    LegalSection(
      heading: '9. Children',
      paragraphs: [
        'Convertly is a general-purpose utility and is not directed at children. We do not knowingly collect personal information from children.',
      ],
    ),
    LegalSection(
      heading: '10. Changes to this policy',
      paragraphs: [
        'We may update this policy. The effective date above shows the latest version. Significant changes will be shown in the app.',
      ],
    ),
    LegalSection(
      heading: '11. Contact',
      paragraphs: [
        'Questions about this policy: $supportEmail',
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
      heading: '1. The service',
      paragraphs: [
        'Convertly converts files between formats. We may change, limit or stop features at any time.',
      ],
    ),
    LegalSection(
      heading: '2. Your files and your rights',
      paragraphs: [
        "You keep all rights to your files. You confirm that you own the files you upload or have permission to convert them, and that doing so does not break any law or anyone else's rights. We only use your files to perform the conversion you request.",
      ],
    ),
    LegalSection(
      heading: '3. Acceptable use',
      paragraphs: [
        'You agree not to:',
        '• Upload content that is illegal, or that you do not have the right to process.',
        '• Upload malware or files designed to harm the service or other people.',
        '• Try to bypass file limits, rate limits or security measures.',
        '• Overload or interfere with the service, or attempt to access it in unauthorised ways.',
        '• Use the service to harm, harass or deceive others.',
        'We may block or limit access, or remove files, when we believe these terms are being broken.',
      ],
    ),
    LegalSection(
      heading: '4. Limits',
      paragraphs: [
        'Files must stay within the size and type limits shown in the app (currently up to 50 MB per file, and up to 15 MB for Office documents). Limits may change. We may reject files that are too large, too complex, damaged or password-protected.',
      ],
    ),
    LegalSection(
      heading: '5. Temporary storage, no backup',
      paragraphs: [
        'Uploaded files and results are deleted automatically about 24 hours after upload. Convertly is a conversion tool, not a storage service. Keep your own copies of important files and download results promptly (saved files remain in the Convertly folder on your device). We cannot restore deleted server files.',
      ],
    ),
    LegalSection(
      heading: '6. Conversion quality',
      paragraphs: [
        'We try to produce accurate results, but we do not guarantee that a converted file will be identical to the original. Layouts, fonts, formatting and special features may change, especially for conversions marked as approximate, such as PDF to Word or PowerPoint to Word. Please check the result before you rely on it.',
      ],
    ),
    LegalSection(
      heading: '7. Availability',
      paragraphs: [
        'The service is provided free and may be slow, unavailable or interrupted from time to time, including a short start-up delay after inactivity. We do not promise any particular uptime or processing time.',
      ],
    ),
    LegalSection(
      heading: '8. No warranty',
      paragraphs: [
        'Convertly is provided "as is" and "as available", without warranties of any kind, to the extent allowed by law.',
      ],
    ),
    LegalSection(
      heading: '9. Limitation of liability',
      paragraphs: [
        'To the extent allowed by law, $developerName is not liable for any indirect or consequential loss, or for loss of data, files, profits or business arising from your use of Convertly. Nothing in these terms limits liability that cannot be limited by law.',
      ],
    ),
    LegalSection(
      heading: '10. Privacy',
      paragraphs: [
        'How we handle your information is described in the Privacy Policy.',
      ],
    ),
    LegalSection(
      heading: '11. Changes',
      paragraphs: [
        'We may update these terms. Continuing to use the app after an update means you accept the new terms. The effective date above shows the latest version.',
      ],
    ),
    LegalSection(
      heading: '12. Governing law',
      paragraphs: [
        'These terms are governed by $governingLaw.',
      ],
    ),
    LegalSection(
      heading: '13. Contact',
      paragraphs: [
        supportEmail,
      ],
    ),
  ];
}
