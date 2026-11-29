import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/tool_availability_provider.dart';
import 'package:convertly_mobile/core/services/formats_state_provider.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:convertly_mobile/domain/models/format_pair.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Searchable modal sheet displaying all backend-supported conversion pairs.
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

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final formatsState = ref.watch(formatsCatalogProvider);
    final query = _query.trim().toLowerCase();

    final pairs = formatsState is FormatsLoaded
        ? formatsState.catalog.pairs.where((p) => p.source != p.target).where((
            p,
          ) {
            if (query.isEmpty) return true;
            return p.source.contains(query) ||
                p.target.contains(query) ||
                '${p.source} to ${p.target}'.contains(query);
          }).toList()
        : const <FormatPair>[];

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
                  hintText: 'Search formats (e.g. PNG, DOCX)',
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
              else if (pairs.isEmpty)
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
                  child: ListView.separated(
                    controller: scrollController,
                    itemCount: pairs.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.xs),
                    itemBuilder: (context, index) {
                      final pair = pairs[index];
                      final availability = ref.watch(
                        toolAvailabilityProvider(
                          ToolAvailabilityQuery(
                            sourceFormat: pair.source,
                            targetFormat: pair.target,
                          ),
                        ),
                      );
                      final label =
                          '${pair.source.toUpperCase()} → ${pair.target.toUpperCase()}';
                      return ToolAvailabilityCard(
                        toolName: label,
                        availability: availability,
                        compact: true,
                        onTap: () {},
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              Text(
                                label,
                                style: AppTypography.mono(
                                  color: colors.primaryText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                pair.converter,
                                style: textTheme.bodySmall,
                              ),
                            ],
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
