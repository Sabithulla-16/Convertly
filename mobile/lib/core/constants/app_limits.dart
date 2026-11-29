/// Fallback file-size limits used when the backend does not expose per-type limits.
///
/// If `/health` or `/formats` provides dynamic limits, those override these defaults.
abstract final class AppLimits {
  static const int defaultMaxFileSizeMb = 50;
  static const int officeMaxFileSizeMb = 15;
  static const int fileTtlHours = 24;

  static const Set<String> officeExtensions = {
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'odt',
    'ods',
    'odp',
  };

  /// Returns the size limit in bytes for [extension].
  ///
  /// Uses [overallMaxMb] (from `/health` if available) as the cap for general files,
  /// and [officeMaxFileSizeMb] for Office documents when [overallMaxMb] is higher.
  static int maxBytesForExtension(
    String extension, {
    int overallMaxMb = defaultMaxFileSizeMb,
  }) {
    final normalized = extension.trim().toLowerCase().replaceFirst(
      RegExp(r'^\.'),
      '',
    );
    final effectiveMb =
        officeExtensions.contains(normalized) &&
            overallMaxMb > officeMaxFileSizeMb
        ? officeMaxFileSizeMb
        : overallMaxMb;
    return effectiveMb * 1024 * 1024;
  }

  static int maxMbForExtension(
    String extension, {
    int overallMaxMb = defaultMaxFileSizeMb,
  }) {
    final normalized = extension.trim().toLowerCase().replaceFirst(
      RegExp(r'^\.'),
      '',
    );
    if (officeExtensions.contains(normalized) &&
        overallMaxMb > officeMaxFileSizeMb) {
      return officeMaxFileSizeMb;
    }
    return overallMaxMb;
  }
}
