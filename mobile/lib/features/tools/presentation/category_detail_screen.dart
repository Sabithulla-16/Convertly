import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/providers/tool_availability_provider.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/domain/models/tool_availability.dart';
import 'package:convertly_mobile/features/home/presentation/widgets/skeleton_box.dart';
import 'package:convertly_mobile/features/tools/domain/tool_category.dart';
import 'package:convertly_mobile/features/tools/domain/tool_item_metadata.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 07 – Category Detail: Reusable screen driven by [ToolCategoryInfo].
class CategoryDetailScreen extends ConsumerStatefulWidget {
  const CategoryDetailScreen({
    required this.categoryId,
    super.key,
  });

  final String categoryId;

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _openSetup(ToolItemMetadata item) {
    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.selection(enabled: haptics));
    unawaited(
      context.push(
        '${AppRoutes.setup}?source=${item.source}&target=${item.target}',
      ),
    );
  }

  void _openOperation(ToolOperation op) {
    final haptics = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.selection(enabled: haptics));
    unawaited(context.push('${AppRoutes.toolOperation}/${op.id}'));
  }

  @override
  Widget build(BuildContext context) {
    final categoryInfo = ToolCategoryInfo.byId(widget.categoryId);
    if (categoryInfo == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Category')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Category not found.',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.tools),
                  child: const Text('Back to Tools'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final formatsService = ref.watch(formatsServiceProvider);
    final query = _query.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text(categoryInfo.title),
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
                // Category Introduction Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.selectedBackground,
                            borderRadius: AppRadius.mdAll,
                          ),
                          child: Icon(
                            categoryInfo.icon,
                            color: colors.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                categoryInfo.title,
                                style: textTheme.headlineSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                categoryInfo.description,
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

                // Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search within ${categoryInfo.title}',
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

                if (formatsState is FormatsLoaded &&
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
                    children: [
                      SkeletonBox(width: double.infinity, height: 72),
                      SizedBox(height: AppSpacing.sm),
                      SkeletonBox(width: double.infinity, height: 72),
                      SizedBox(height: AppSpacing.sm),
                      SkeletonBox(width: double.infinity, height: 72),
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
                else if (formatsState is FormatsLoaded) ...[
                  () {
                    final allTools = ToolMetadataCatalog.itemsForCategory(
                      category: categoryInfo.category,
                      catalog: formatsState.catalog,
                      service: formatsService,
                    );
                    final allOps = ToolOperationsCatalog.supportedForCategory(
                      categoryInfo.category,
                      formatsService,
                    );

                    final filtered = query.isEmpty
                        ? allTools
                        : allTools
                              .where(
                                (t) =>
                                    t.name.toLowerCase().contains(query) ||
                                    t.description.toLowerCase().contains(
                                      query,
                                    ) ||
                                    t.source.contains(query) ||
                                    t.target.contains(query),
                              )
                              .toList();
                    final filteredOps = query.isEmpty
                        ? allOps
                        : allOps
                              .where(
                                (op) =>
                                    op.name.toLowerCase().contains(query) ||
                                    op.description.toLowerCase().contains(
                                      query,
                                    ),
                              )
                              .toList();

                    if (allTools.isEmpty && allOps.isEmpty) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            children: [
                              const Icon(Symbols.info, size: 36),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No conversions available in this category yet.',
                                style: textTheme.titleMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              OutlinedButton(
                                onPressed: () => context.pop(),
                                child: const Text('Back to Tools'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    if (filtered.isEmpty && filteredOps.isEmpty) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            children: [
                              const Icon(Symbols.search_off, size: 36),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No matching conversions',
                                style: textTheme.titleMedium,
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

                    final popular = filtered
                        .where((t) => t.isPopular)
                        .take(4)
                        .toList();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (popular.isNotEmpty) ...[
                          Text(
                            'POPULAR CONVERSIONS',
                            style: textTheme.labelSmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final width =
                                  (constraints.maxWidth - AppSpacing.sm) / 2;
                              return Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.sm,
                                children: popular.map((item) {
                                  return SizedBox(
                                    width: width,
                                    child: _PopularShortcutCard(
                                      item: item,
                                      onTap: () => _openSetup(item),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.xl),
                        ],
                        if (filteredOps.isNotEmpty) ...[
                          Text(
                            categoryInfo.id == 'image'
                                ? 'IMAGE TOOLS (${filteredOps.length})'
                                : 'PDF TOOLS (${filteredOps.length})',
                            style: textTheme.labelSmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          ...filteredOps.map(
                            (op) => Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.sm,
                              ),
                              child: _OperationRowCard(
                                operation: op,
                                onTap: () => _openOperation(op),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        Text(
                          'ALL AVAILABLE TOOLS (${filtered.length})',
                          style: textTheme.labelSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        ...filtered.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: _ToolRowCard(
                              item: item,
                              onTap: () => _openSetup(item),
                            ),
                          ),
                        ),
                      ],
                    );
                  }(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PopularShortcutCard extends ConsumerWidget {
  const _PopularShortcutCard({
    required this.item,
    required this.onTap,
  });

  final ToolItemMetadata item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final availability = ref.watch(
      toolAvailabilityProvider(
        ToolAvailabilityQuery(
          sourceFormat: item.source,
          targetFormat: item.target,
        ),
      ),
    );
    return ToolAvailabilityCard(
      toolName: item.name,
      availability: availability,
      compact: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${item.source.toUpperCase()} → ${item.target.toUpperCase()}',
                style: AppTypography.mono(
                  color: colors.primaryText,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Symbols.arrow_forward, size: 16, color: colors.primary),
          ],
        ),
      ),
    );
  }
}

class _ToolRowCard extends ConsumerWidget {
  const _ToolRowCard({
    required this.item,
    required this.onTap,
  });

  final ToolItemMetadata item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(
      toolAvailabilityProvider(
        ToolAvailabilityQuery(
          sourceFormat: item.source,
          targetFormat: item.target,
        ),
      ),
    );
    return _CategoryActionRowCard(
      icon: item.icon,
      title: item.name,
      description: item.description,
      availability: availability,
      onTap: onTap,
    );
  }
}

class _OperationRowCard extends ConsumerWidget {
  const _OperationRowCard({
    required this.operation,
    required this.onTap,
  });

  final ToolOperation operation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(
      toolAvailabilityProvider(
        ToolAvailabilityQuery(
          sourceFormat: operation.sourceFormat,
          targetFormat: operation.targetFormat,
          action: operation.action,
        ),
      ),
    );
    return _CategoryActionRowCard(
      icon: operation.icon,
      title: operation.name,
      description: operation.description,
      availability: availability,
      onTap: onTap,
    );
  }
}

class _CategoryActionRowCard extends StatelessWidget {
  const _CategoryActionRowCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.availability,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final ToolAvailability availability;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return ToolAvailabilityCard(
      toolName: title,
      availability: availability,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.selectedBackground,
                borderRadius: AppRadius.mdAll,
              ),
              child: Icon(icon, color: colors.primary, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(description, style: textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(Symbols.arrow_forward, size: 20, color: colors.primary),
          ],
        ),
      ),
    );
  }
}
