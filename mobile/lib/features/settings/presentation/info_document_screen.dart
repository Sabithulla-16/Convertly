import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/constants/legal_content.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

/// In-app static document screen for Privacy, Terms of Use, and About Convertly.
class InfoDocumentScreen extends ConsumerWidget {
  const InfoDocumentScreen({
    required this.title,
    required this.sections,
    this.headerTitle,
    this.headerSubtitle,
    this.headerIcon,
    this.showBrandAndVersion = false,
    super.key,
  });

  const InfoDocumentScreen.privacy({super.key})
    : title = LegalContent.privacyTitle,
      headerTitle = LegalContent.privacyHeader,
      headerSubtitle = LegalContent.privacySubtitle,
      headerIcon = Symbols.privacy_tip,
      showBrandAndVersion = false,
      sections = LegalContent.privacySections;

  const InfoDocumentScreen.terms({super.key})
    : title = LegalContent.termsTitle,
      headerTitle = LegalContent.termsHeader,
      headerSubtitle = LegalContent.termsSubtitle,
      headerIcon = Symbols.gavel,
      showBrandAndVersion = false,
      sections = LegalContent.termsSections;

  const InfoDocumentScreen.about({super.key})
    : title = LegalContent.aboutTitle,
      headerTitle = LegalContent.aboutAppName,
      headerSubtitle = LegalContent.aboutTagline,
      headerIcon = null,
      showBrandAndVersion = true,
      sections = LegalContent.aboutSections;

  final String title;
  final String? headerTitle;
  final String? headerSubtitle;
  final IconData? headerIcon;
  final bool showBrandAndVersion;
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.appColors;
    final versionAsync = showBrandAndVersion
        ? ref.watch(appVersionProvider)
        : null;
    final versionText = switch (versionAsync) {
      AsyncData(:final value) when value != null && value.isNotEmpty =>
        'Version $value',
      _ => null,
    };

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (headerTitle != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showBrandAndVersion)
                            const BrandMark(size: 44)
                          else if (headerIcon != null)
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: colors.selectedBackground,
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(
                                headerIcon,
                                color: colors.primary,
                                size: 22,
                              ),
                            ),
                          if (showBrandAndVersion || headerIcon != null)
                            const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  headerTitle!,
                                  style: textTheme.headlineMedium,
                                ),
                                if (headerSubtitle != null) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    headerSubtitle!,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.secondaryText,
                                    ),
                                  ),
                                ],
                                if (versionText != null) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    versionText,
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colors.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                for (var i = 0; i < sections.length; i++) ...[
                  _LegalSectionCard(section: sections[i]),
                  if (i < sections.length - 1)
                    const SizedBox(height: AppSpacing.md),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalSectionCard extends StatelessWidget {
  const _LegalSectionCard({required this.section});

  final LegalSection section;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.appColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (section.heading != null) ...[
              Text(
                section.heading!,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            for (var i = 0; i < section.paragraphs.length; i++) ...[
              Text(
                section.paragraphs[i],
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.primaryText,
                ),
              ),
              if (i < section.paragraphs.length - 1)
                const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}
