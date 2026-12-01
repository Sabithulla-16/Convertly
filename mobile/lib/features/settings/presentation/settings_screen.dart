import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/constants/app_limits.dart';
import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/features/settings/presentation/info_document_screen.dart';
import 'package:convertly_mobile/features/settings/presentation/supported_formats_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 06 – Settings: Manage local preferences and view app information.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _themeLabel(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };
  }

  Future<void> _showThemePicker(ThemeMode current) async {
    final selected = await showModalBottomSheet<ThemeMode>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Appearance',
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final mode in ThemeMode.values)
                  ListTile(
                    leading: Icon(
                      mode == ThemeMode.light
                          ? Symbols.light_mode
                          : mode == ThemeMode.dark
                          ? Symbols.dark_mode
                          : Symbols.brightness_auto,
                    ),
                    title: Text(_themeLabel(mode)),
                    trailing: current == mode
                        ? Icon(Symbols.check, color: ctx.appColors.primary)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(mode),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null) {
      final haptics = ref.read(hapticsEnabledProvider);
      unawaited(HapticsHelper.selection(enabled: haptics));
      await ref.read(themeModeProvider.notifier).setThemeMode(selected);
    }
  }

  Future<void> _openSupportedFormats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SupportedFormatsSheet(),
    );
  }

  void _openDoc(InfoDocumentScreen screen) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => screen),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final themeMode = ref.watch(themeModeProvider);
    final hapticsEnabled = ref.watch(hapticsEnabledProvider);
    final formatsService = ref.watch(formatsServiceProvider);
    final formatsState = ref.watch(formatsCatalogProvider);
    final versionAsync = ref.watch(appVersionProvider);
    final versionLabel = switch (versionAsync) {
      AsyncData(:final value) when value != null && value.isNotEmpty =>
        'Version $value',
      _ => 'Version',
    };

    final maxMb = formatsService.overallMaxFileSizeMb;
    final pairCount = formatsState is FormatsLoaded
        ? formatsState.catalog.pairs.where((p) => p.source != p.target).length
        : null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 32),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                'Convertly',
                style: textTheme.headlineSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                Text('Settings', style: textTheme.headlineLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Manage your app preferences.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // GENERAL
                Text('GENERAL', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _SettingsRow(
                        icon: Symbols.light_mode,
                        title: 'Appearance',
                        subtitle: 'Choose your preferred theme',
                        trailingText: _themeLabel(themeMode),
                        onTap: () => _showThemePicker(themeMode),
                      ),
                      const Divider(),
                      const _SettingsRow(
                        icon: Symbols.language,
                        title: 'Language',
                        subtitle: 'Application language',
                        trailingText: 'English',
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            const _IconBadge(icon: Symbols.vibration),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Haptic Feedback',
                                    style: textTheme.titleMedium,
                                  ),
                                  Text(
                                    'Vibrate on key interactions',
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: hapticsEnabled,
                              onChanged: (value) async {
                                await ref
                                    .read(hapticsEnabledProvider.notifier)
                                    .setEnabled(enabled: value);
                                unawaited(
                                  HapticsHelper.selection(enabled: value),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // FILE PREFERENCES
                Text('FILE PREFERENCES', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _SettingsRow(
                        icon: Symbols.description,
                        title: 'Maximum File Size',
                        subtitle: AppConfig.serverToolsEnabled
                            ? '$maxMb MB general • ${AppLimits.officeMaxFileSizeMb} MB Office'
                            : '$maxMb MB PDFs • 30 MB images • 25 MB data • 15 MB text',
                        trailingText: '$maxMb MB',
                      ),
                      const Divider(),
                      _SettingsRow(
                        icon: Symbols.swap_horiz,
                        title: 'Supported Formats',
                        subtitle: 'Browse all available conversion pairs',
                        trailingText: pairCount != null
                            ? '$pairCount pairs'
                            : 'View',
                        onTap: _openSupportedFormats,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // ABOUT & PRIVACY
                Text('ABOUT & PRIVACY', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _SettingsRow(
                        icon: Symbols.privacy_tip,
                        title: 'Privacy',
                        subtitle: '24-hour file deletion & local preferences',
                        onTap: () =>
                            _openDoc(const InfoDocumentScreen.privacy()),
                      ),
                      const Divider(),
                      _SettingsRow(
                        icon: Symbols.gavel,
                        title: 'Terms of Use',
                        subtitle: 'Usage guidelines and limits',
                        onTap: () => _openDoc(const InfoDocumentScreen.terms()),
                      ),
                      const Divider(),
                      _SettingsRow(
                        icon: Symbols.info,
                        title: 'About Convertly',
                        subtitle: 'Universal File Converter',
                        onTap: () => _openDoc(const InfoDocumentScreen.about()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // Application Info Footer
                Center(
                  child: Column(
                    children: [
                      const BrandMark(size: 36),
                      const SizedBox(height: AppSpacing.sm),
                      Text('Convertly', style: textTheme.titleMedium),
                      Text(
                        'Universal File Converter',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        versionLabel,
                        style: textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.selectedBackground,
        borderRadius: AppRadius.mdAll,
      ),
      child: Icon(icon, color: colors.primary, size: 20),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailingText,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailingText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              _IconBadge(icon: icon),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleMedium),
                    Text(subtitle, style: textTheme.bodySmall),
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: AppSpacing.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                    trailingText!,
                    style: textTheme.labelMedium,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              if (onTap != null) ...[
                const SizedBox(width: AppSpacing.xs),
                Icon(Symbols.chevron_right, color: colors.secondaryText),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
