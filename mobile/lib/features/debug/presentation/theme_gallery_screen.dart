import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Debug-only screen to inspect all design tokens and component themes.
class ThemeGalleryScreen extends StatelessWidget {
  const ThemeGalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Theme Gallery (Debug)')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Color Tokens', style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _Swatch(label: 'Primary', color: colors.primary),
              _Swatch(label: 'Forest', color: colors.forestGreen),
              _Swatch(label: 'Secondary', color: colors.secondaryGreen),
              _Swatch(label: 'Background', color: colors.background),
              _Swatch(label: 'Card', color: colors.cardBackground),
              _Swatch(label: 'Elevated', color: colors.elevatedCard),
              _Swatch(label: 'Selected', color: colors.selectedBackground),
              _Swatch(label: 'Border', color: colors.border),
              _Swatch(label: 'Error', color: colors.error),
              _Swatch(label: 'Warning', color: colors.warning),
              _Swatch(label: 'Info', color: colors.info),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Typography', style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          Text('Headline Large (26)', style: textTheme.headlineLarge),
          Text('Headline Medium (22)', style: textTheme.headlineMedium),
          Text('Headline Small (18)', style: textTheme.headlineSmall),
          Text('Body Large (16)', style: textTheme.bodyLarge),
          Text('Body Medium (14)', style: textTheme.bodyMedium),
          Text('Body Small (12)', style: textTheme.bodySmall),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'report_2026_final.pdf • 4.2 MB',
            style: AppTypography.mono(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Components', style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: () {},
            icon: const Icon(Symbols.upload_file),
            label: const Text('Primary Filled Button'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Symbols.folder_open),
            label: const Text('Secondary Outlined Button'),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Icon(Symbols.description, color: colors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Card Title', style: textTheme.titleMedium),
                        Text(
                          'Card supporting text',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Wrap(
            spacing: AppSpacing.sm,
            children: [
              Chip(label: Text('PDF')),
              ChoiceChip(label: Text('DOCX'), selected: true),
              ChoiceChip(label: Text('PNG'), selected: false),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const TextField(
            decoration: InputDecoration(
              hintText: 'Search tools or formats',
              prefixIcon: Icon(Symbols.search),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 100,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.smAll,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: color,
              borderRadius: AppRadius.smAll,
              border: Border.all(color: colors.border),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}
