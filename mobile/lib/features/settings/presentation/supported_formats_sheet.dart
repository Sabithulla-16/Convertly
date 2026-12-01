import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Searchable modal sheet displaying supported conversion pairs grouped by category.
class SupportedFormatsSheet extends ConsumerStatefulWidget {
  const SupportedFormatsSheet({super.key});

  @override
  ConsumerState<SupportedFormatsSheet> createState() =>
      _SupportedFormatsSheetState();
}

class _SupportedFormatsSheetState extends ConsumerState<SupportedFormatsSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _categoryLabel(FormatCategory category) {
    return switch (category) {
      FormatCategory.image => 'Images',
      FormatCategory.pdf => 'PDF',
      FormatCategory.data => 'Data',
      FormatCategory.text => 'Text & Documents',
      FormatCategory.office => 'Office',
      FormatCategory.other => 'Other',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final formatsService = ref.watch(formatsServiceProvider);
    final query = _query.trim().toLowerCase();

    final pairs = formatsState is FormatsLoaded
        ? formatsState.catalog.pairs.where((p) => p.source != p.target).where((
            p,
          ) {
            if (query.isEmpty) return true;
            return p.source.contains(query) ||
                p.target.contains(query) ||
                '${p.source} to ${p.target}'.contains(query) ||
                '${p.source} -> ${p.target}'.contains(query);
          }).toList()
        : const <FormatPair>[];

    final grouped = <FormatCategory, List<FormatPair>>{};
    for (final pair in pairs) {
      final category = formatsService.categoryOf(pair.source);
      grouped.putIfAbsent(category, () => <FormatPair>[]).add(pair);
    }

    final rows = <({String? header, FormatPair? pair})>[];
    for (final category in FormatCategory.values) {
      final list = grouped[category];
      if (list == null || list.isEmpty) continue;
      list.sort(
        (a, b) =>
            '${a.source}->${a.target}'.compareTo('${b.source}->${b.target}'),
      );
      rows.add((header: _categoryLabel(category), pair: null));
      for (final p in list) {
        rows.add((header: null, pair: p));
      }
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Supported Formats',
                      style: textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Symbols.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search formats (e.g. PNG, JPG, CSV)',
                  prefixIcon: const Icon(Symbols.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Symbols.close),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (formatsState is FormatsLoading)
                const Center(child: CircularProgressIndicator())
              else if (formatsState is FormatsError)
                Text(
                  formatsState.error.friendlyMessage,
                  style: textTheme.bodyMedium,
                )
              else if (rows.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      'No matching formats found.',
                      style: textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      if (row.header != null) {
                        return Padding(
                          padding: EdgeInsets.only(
                            top: index == 0 ? 0 : AppSpacing.md,
                            bottom: AppSpacing.xs,
                          ),
                          child: Text(
                            row.header!.toUpperCase(),
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.secondaryText,
                            ),
                          ),
                        );
                      }
                      final pair = row.pair!;
                      final label =
                          '${pair.source.toUpperCase()} → ${pair.target.toUpperCase()}';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(
                              label,
                              style: AppTypography.mono(
                                color: colors.primaryText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
