import 'dart:async';

import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/providers/tool_availability_provider.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/widgets/brand_mark.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/domain/models/formats_catalog.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';
import 'package:convertly_mobile/features/home/presentation/widgets/skeleton_box.dart';
import 'package:convertly_mobile/features/tools/domain/tool_category.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 05 – Tools: Discover conversion categories and popular pairs.
class ToolsScreen extends ConsumerStatefulWidget {
  const ToolsScreen({super.key});

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  static const List<({String source, String target, String subtitle})>
  _popularCandidates = [
    (source: 'png', target: 'jpg', subtitle: 'Image'),
    (source: 'jpg', target: 'webp', subtitle: 'Image'),
    (source: 'pdf', target: 'jpg', subtitle: 'PDF'),
    (source: 'csv', target: 'json', subtitle: 'Data'),
    (source: 'pdf', target: 'docx', subtitle: 'Document'),
    (source: 'docx', target: 'pdf', subtitle: 'Office'),
    (source: 'csv', target: 'xlsx', subtitle: 'Data'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  List<String> _formatsForCategory(
    ToolCategoryInfo info,
    FormatsCatalog catalog,
    FormatsService service,
  ) {
    if (info.category == FormatCategory.pdf) {
      final ops =
          ToolOperationsCatalog.supportedForCategory(
            FormatCategory.pdf,
            service,
          ).map(
            (op) => op.name.replaceFirst(' PDF', '').replaceFirst(' Pages', ''),
          );
      final combined = <String>{
        'PDF',
        ...ops,
      }.toList();
      if (combined.length > 1) return combined;
    }

    final sources =
        catalog.bySource.keys
            .where((src) => service.categoryOf(src) == info.category)
            .map((e) => e.toUpperCase())
            .toList()
          ..sort();
    if (sources.isNotEmpty) return sources;

    return catalog.pairs
        .where(
          (p) =>
              p.source != p.target &&
              (service.categoryOf(p.source) == info.category ||
                  service.categoryOf(p.target) == info.category),
        )
        .map((p) => p.target.toUpperCase())
        .toSet()
        .toList()
      ..sort();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final formatsService = ref.watch(formatsServiceProvider);
    final query = _query.trim().toLowerCase();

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
                Text('Explore Tools', style: textTheme.headlineLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Everything you need to convert and manage your files.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search tools or formats',
                    prefixIcon: const Icon(Symbols.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Symbols.close),
                            onPressed: _clearSearch,
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                if (AppConfig.serverToolsEnabled &&
                    formatsState is FormatsLoaded &&
                    formatsState.isOfflineCache)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colors.warningContainer,
                        borderRadius: AppRadius.mdAll,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Symbols.cloud_off,
                            size: 18,
                            color: colors.onWarningContainer,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Offline • Showing cached formats',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onWarningContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (formatsState is FormatsLoading)
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 140, height: 18),
                      SizedBox(height: AppSpacing.sm),
                      SkeletonBox(width: double.infinity, height: 72),
                      SizedBox(height: AppSpacing.md),
                      SkeletonBox(width: double.infinity, height: 96),
                      SizedBox(height: AppSpacing.md),
                      SkeletonBox(width: double.infinity, height: 96),
                    ],
                  )
                else if (formatsState is FormatsError)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          Icon(Symbols.error, color: colors.error, size: 32),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            formatsState.error.friendlyMessage,
                            style: textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(formatsCatalogProvider.notifier)
                                .load(forceRefresh: true),
                            icon: const Icon(Symbols.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (formatsState is FormatsLoaded)
                  _buildLoadedContent(
                    context: context,
                    catalog: formatsState.catalog,
                    service: formatsService,
                    query: query,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadedContent({
    required BuildContext context,
    required FormatsCatalog catalog,
    required FormatsService service,
    required String query,
  }) {
    final textTheme = Theme.of(context).textTheme;

    final popular = _popularCandidates
        .where((pair) {
          if (!service.isSupported(pair.source, pair.target)) return false;
          if (query.isEmpty) return true;
          return pair.source.contains(query) ||
              pair.target.contains(query) ||
              '${pair.source} ${pair.target}'.contains(query);
        })
        .take(4)
        .toList();

    final categories = ToolCategoryInfo.all.where((cat) {
      final chips = _formatsForCategory(cat, catalog, service);
      if (chips.isEmpty) return false;
      if (query.isEmpty) return true;
      return cat.title.toLowerCase().contains(query) ||
          cat.description.toLowerCase().contains(query) ||
          chips.any((c) => c.toLowerCase().contains(query));
    }).toList();

    if (popular.isEmpty && categories.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              const Icon(Symbols.search_off, size: 36),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'No matching tools or formats',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                AppConfig.serverToolsEnabled
                    ? 'Try searching for PDF, PNG, DOCX, or CSV.'
                    : 'Try searching for PDF, PNG, JPG, or CSV.',
                style: textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: _clearSearch,
                child: const Text('Clear search'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (popular.isNotEmpty) ...[
          Text('POPULAR CONVERSIONS', style: textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: popular.map((pair) {
                  return SizedBox(
                    width: width,
                    child: _PopularPairCard(
                      source: pair.source,
                      target: pair.target,
                      subtitle: pair.subtitle,
                      onTap: () {
                        final haptics = ref.read(hapticsEnabledProvider);
                        unawaited(HapticsHelper.selection(enabled: haptics));
                        unawaited(
                          context.push(
                            '${AppRoutes.setup}?source=${pair.source}&target=${pair.target}',
                          ),
                        );
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        if (categories.isNotEmpty) ...[
          Text('ALL CATEGORIES', style: textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  final haptics = ref.read(hapticsEnabledProvider);
                  unawaited(HapticsHelper.selection(enabled: haptics));
                  context.go(AppRoutes.scannerHome);
                },
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: context.appColors.selectedBackground,
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: Icon(
                          Symbols.document_scanner,
                          color: context.appColors.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Document Scanner',
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Scan documents offline to PDF, JPG, or PNG',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.chevron_right,
                        color: context.appColors.secondaryText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...categories.map((cat) {
            final chips = _formatsForCategory(cat, catalog, service);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _CategoryCard(
                info: cat,
                formatChips: chips,
                onTap: () {
                  final haptics = ref.read(hapticsEnabledProvider);
                  unawaited(HapticsHelper.selection(enabled: haptics));
                  unawaited(context.push('${AppRoutes.tools}/${cat.id}'));
                },
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _PopularPairCard extends ConsumerWidget {
  const _PopularPairCard({
    required this.source,
    required this.target,
    required this.subtitle,
    required this.onTap,
  });

  final String source;
  final String target;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final availability = ref.watch(
      toolAvailabilityProvider(
        ToolAvailabilityQuery(sourceFormat: source, targetFormat: target),
      ),
    );
    final label = '${source.toUpperCase()} to ${target.toUpperCase()}';

    return ToolAvailabilityCard(
      toolName: label,
      availability: availability,
      compact: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${source.toUpperCase()} → ${target.toUpperCase()}',
                    style: AppTypography.mono(
                      color: colors.primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(subtitle, style: textTheme.bodySmall),
                ],
              ),
            ),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: colors.selectedBackground,
                borderRadius: AppRadius.smAll,
              ),
              child: Icon(
                Symbols.arrow_forward,
                size: 16,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({
    required this.info,
    required this.formatChips,
    required this.onTap,
  });

  final ToolCategoryInfo info;
  final List<String> formatChips;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final execClass = info.id == 'office'
        ? ToolExecutionClass.serverOnly
        : ToolExecutionClass.local;
    final availability = ref.watch(
      executionClassAvailabilityProvider(execClass),
    );

    return ToolAvailabilityCard(
      toolName: info.title,
      availability: availability,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.selectedBackground,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Icon(info.icon, color: colors.primary, size: 22),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(info.title, style: textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.xs),
                      Text(info.description, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                Icon(Symbols.chevron_right, color: colors.secondaryText),
              ],
            ),
            if (formatChips.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: formatChips.take(6).map((fmt) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: AppRadius.smAll,
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      fmt,
                      style: AppTypography.mono(
                        color: colors.primaryText,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
