import 'dart:async';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/theme/app_typography.dart';
import 'package:convertly_mobile/core/utils/file_format_utils.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Reusable multi-file selector with drag & button reordering, size bar, and duplicate warnings.
class MultiFilePicker extends StatelessWidget {
  const MultiFilePicker({
    required this.files,
    required this.maxTotalBytes,
    required this.maxFiles,
    required this.onAddFiles,
    required this.onRemoveAt,
    required this.onReorder,
    this.addLabel = 'Add Files',
    this.isPicking = false,
    super.key,
  });

  final List<PickedFileInfo> files;
  final int maxTotalBytes;
  final int maxFiles;
  final VoidCallback onAddFiles;
  final ValueChanged<int> onRemoveAt;
  final void Function(int oldIndex, int newIndex) onReorder;
  final String addLabel;
  final bool isPicking;

  bool get _hasDuplicates {
    final names = files.map((f) => f.filename.toLowerCase()).toList();
    return names.toSet().length != names.length;
  }

  void _moveAndAnnounce(BuildContext context, int from, int to) {
    onReorder(from, to > from ? to + 1 : to);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Moved file to position ${to + 1} of ${files.length}',
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final totalBytes = files.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    final ratio = maxTotalBytes > 0
        ? (totalBytes / maxTotalBytes).clamp(0.0, 1.0)
        : 0.0;
    final overLimit = totalBytes > maxTotalBytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Total size bar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Text(
                        '${files.length} / $maxFiles files',
                        style: textTheme.labelMedium,
                      ),
                      Text(
                        '${FileFormatUtils.formatBytes(totalBytes)} of ${FileFormatUtils.formatBytes(maxTotalBytes)}',
                        style: AppTypography.mono(
                          color: overLimit
                              ? colors.error
                              : colors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: AppRadius.fullAll,
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: colors.border,
                    color: overLimit ? colors.error : colors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_hasDuplicates) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.warningContainer,
              borderRadius: AppRadius.smAll,
            ),
            child: Row(
              children: [
                Icon(
                  Symbols.warning,
                  size: 18,
                  color: colors.onWarningContainer,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Duplicate file name detected. Check that you did not add the same file twice.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onWarningContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: AppSpacing.md),

        if (files.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                children: [
                  Icon(Symbols.upload_file, size: 36, color: colors.primary),
                  const SizedBox(height: AppSpacing.sm),
                  Text('No files added yet', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Add files in the order you want them combined.',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: files.length,
            onReorder: onReorder,
            itemBuilder: (context, index) {
              final file = files[index];
              return Padding(
                key: ValueKey('${file.filename}_$index'),
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Semantics(
                  label:
                      'File ${index + 1} of ${files.length}: ${file.filename}',
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: SizedBox(
                              width: AppSpacing.minTouchTarget,
                              height: AppSpacing.minTouchTarget,
                              child: Icon(
                                Symbols.drag_handle,
                                color: colors.secondaryText,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  FileFormatUtils.truncateMiddle(file.filename),
                                  style: AppTypography.mono(
                                    color: colors.primaryText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  FileFormatUtils.formatBytes(file.sizeBytes),
                                  style: AppTypography.mono(
                                    color: colors.secondaryText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Move up',
                            constraints: const BoxConstraints(
                              minWidth: AppSpacing.minTouchTarget,
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            icon: const Icon(Symbols.arrow_upward, size: 18),
                            onPressed: index > 0
                                ? () => _moveAndAnnounce(
                                    context,
                                    index,
                                    index - 1,
                                  )
                                : null,
                          ),
                          IconButton(
                            tooltip: 'Move down',
                            constraints: const BoxConstraints(
                              minWidth: AppSpacing.minTouchTarget,
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            icon: const Icon(Symbols.arrow_downward, size: 18),
                            onPressed: index < files.length - 1
                                ? () => _moveAndAnnounce(
                                    context,
                                    index,
                                    index + 1,
                                  )
                                : null,
                          ),
                          IconButton(
                            tooltip: 'Remove ${file.filename}',
                            constraints: const BoxConstraints(
                              minWidth: AppSpacing.minTouchTarget,
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            icon: Icon(Symbols.close, color: colors.error),
                            onPressed: () => onRemoveAt(index),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: isPicking || files.length >= maxFiles ? null : onAddFiles,
          icon: const Icon(Symbols.add),
          label: Text(isPicking ? 'Opening...' : addLabel),
        ),
      ],
    );
  }
}
