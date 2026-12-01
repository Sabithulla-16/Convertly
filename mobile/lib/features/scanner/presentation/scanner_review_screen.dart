import 'dart:async';
import 'dart:io';

import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/constants/app_spacing.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/features/scanner/application/scanner_providers.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Screen 2 – Scan Review: Preview, reorder, delete, retake, edit, and continue.
class ScannerReviewScreen extends ConsumerWidget {
  const ScannerReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final sessionState = ref.watch(scannerControllerProvider);
    final notifier = ref.read(scannerControllerProvider.notifier);

    final pages = sessionState is ScannerSessionActive
        ? sessionState.session.pages
        : const <ScanPage>[];
    final selectedIdx = sessionState is ScannerSessionActive && pages.isNotEmpty
        ? sessionState.selectedPageIndex.clamp(0, pages.length - 1)
        : 0;
    final selectedPage = pages.isNotEmpty ? pages[selectedIdx] : null;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to camera',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review Scans'),
            Text(
              '${pages.length} ${pages.length == 1 ? 'page' : 'pages'}',
              style: textTheme.bodySmall?.copyWith(color: colors.secondaryText),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: pages.isEmpty || selectedPage == null
            ? _EmptyReviewView(
                onOpenCamera: () => context.pop(),
              )
            : Column(
                children: [
                  // Large Page Preview keeping aspect ratio + page-number indicator
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: colors.cardBackground,
                              borderRadius: AppRadius.xlAll,
                              border: Border.all(color: colors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Center(
                              child: AspectRatio(
                                aspectRatio:
                                    selectedPage.editedPreviewPath != null &&
                                        selectedPage
                                            .edit
                                            .rotationQuarterTurns
                                            .isOdd
                                    ? 1 / selectedPage.aspectRatio
                                    : selectedPage.aspectRatio,
                                child: _PageImagePreview(
                                  key: ValueKey(
                                    'review_preview_${selectedPage.id}_r${selectedPage.editRevision}',
                                  ),
                                  path: selectedPage.displayPreviewPath,
                                  quarterTurns:
                                      selectedPage.editedPreviewPath != null
                                      ? 0
                                      : selectedPage.edit.rotationQuarterTurns,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: AppSpacing.md,
                            right: AppSpacing.md,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: colors.cameraScrim,
                                borderRadius: AppRadius.fullAll,
                              ),
                              child: Text(
                                'Page ${selectedIdx + 1} of ${pages.length}',
                                style: textTheme.labelSmall?.copyWith(
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Accessible Move-Left / Move-Right & Delete bar for selected page
                  if (pages.length > 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Move page left',
                            onPressed: selectedIdx > 0
                                ? () {
                                    notifier.reorderPage(
                                      selectedIdx,
                                      selectedIdx - 1,
                                    );
                                    unawaited(
                                      SemanticsService.sendAnnouncement(
                                        View.of(context),
                                        'Moved to page $selectedIdx',
                                        Directionality.of(context),
                                      ),
                                    );
                                  }
                                : null,
                            icon: const Icon(Symbols.chevron_left),
                          ),
                          Text(
                            'Reorder page',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.secondaryText,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Move page right',
                            onPressed: selectedIdx < pages.length - 1
                                ? () {
                                    notifier.reorderPage(
                                      selectedIdx,
                                      selectedIdx + 2,
                                    );
                                    unawaited(
                                      SemanticsService.sendAnnouncement(
                                        View.of(context),
                                        'Moved to page ${selectedIdx + 2}',
                                        Directionality.of(context),
                                      ),
                                    );
                                  }
                                : null,
                            icon: const Icon(Symbols.chevron_right),
                          ),
                        ],
                      ),
                    ),

                  // Horizontal Thumbnail Strip with drag-and-drop & delete
                  SizedBox(
                    height: 108,
                    child: ReorderableListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      itemCount: pages.length,
                      onReorder: (oldIndex, newIndex) {
                        notifier.reorderPage(oldIndex, newIndex);
                        unawaited(
                          HapticsHelper.selection(
                            enabled: ref.read(hapticsEnabledProvider),
                          ),
                        );
                        unawaited(
                          SemanticsService.sendAnnouncement(
                            View.of(context),
                            'Page order updated.',
                            Directionality.of(context),
                          ),
                        );
                      },
                      itemBuilder: (context, index) {
                        final page = pages[index];
                        final isSelected = index == selectedIdx;
                        return Padding(
                          key: ValueKey(
                            'review_thumb_${page.id}_r${page.editRevision}',
                          ),
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: _ThumbnailTile(
                            page: page,
                            pageNumber: index + 1,
                            isSelected: isSelected,
                            onTap: () => notifier.selectPage(index),
                            onDelete: () {
                              final wasLast = pages.length == 1;
                              notifier.removePageAt(index);
                              unawaited(
                                SemanticsService.sendAnnouncement(
                                  View.of(context),
                                  'Deleted page ${index + 1}',
                                  Directionality.of(context),
                                ),
                              );
                              if (wasLast) {
                                context.pop();
                              }
                            },
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom Actions: Add Page, Retake, Edit Page, Continue
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      color: colors.cardBackground,
                      border: Border(top: BorderSide(color: colors.border)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _ActionTextButton(
                              icon: Symbols.add_a_photo,
                              label: 'Add Page',
                              onTap: () => context.pop(),
                            ),
                            _ActionTextButton(
                              icon: Symbols.refresh,
                              label: 'Retake',
                              onTap: () => context.push(
                                '${AppRoutes.scannerCamera}?retakePageId=${selectedPage.id}',
                              ),
                            ),
                            _ActionTextButton(
                              icon: Symbols.crop_rotate,
                              label: 'Edit Page',
                              onTap: () => context.push(
                                '${AppRoutes.scannerCrop}/${selectedPage.id}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () =>
                                context.push(AppRoutes.scannerExport),
                            icon: const Icon(Symbols.arrow_forward),
                            label: const Text('Continue'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PageImagePreview extends StatelessWidget {
  const _PageImagePreview({
    required this.path,
    required this.quarterTurns,
    super.key,
  });

  final String path;
  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    if (!file.existsSync()) {
      return Icon(
        Symbols.image,
        size: 48,
        color: context.appColors.secondaryText,
      );
    }
    final image = Image.file(
      file,
      fit: BoxFit.contain,
      gaplessPlayback: true,
    );
    return quarterTurns == 0
        ? image
        : RotatedBox(quarterTurns: quarterTurns, child: image);
  }
}

class _ThumbnailTile extends StatelessWidget {
  const _ThumbnailTile({
    required this.page,
    required this.pageNumber,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
  });

  final ScanPage page;
  final int pageNumber;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final thumbFile = File(page.thumbPath);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          selected: isSelected,
          label: 'Page $pageNumber',
          button: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.mdAll,
            child: Container(
              width: 72,
              height: 92,
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.mdAll,
                border: Border.all(
                  color: isSelected ? colors.primary : colors.border,
                  width: isSelected ? 2.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumbFile.existsSync())
                    RotatedBox(
                      quarterTurns: page.editRevision > 0
                          ? 0
                          : page.edit.rotationQuarterTurns,
                      child: Image.file(
                        thumbFile,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    )
                  else
                    Icon(Symbols.description, color: colors.secondaryText),
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.cameraScrim,
                        borderRadius: AppRadius.smAll,
                      ),
                      child: Text(
                        '$pageNumber',
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Semantics(
            button: true,
            label: 'Delete page $pageNumber',
            child: InkWell(
              onTap: onDelete,
              customBorder: const CircleBorder(),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.error,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Symbols.close,
                  size: 16,
                  color: colors.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionTextButton extends StatelessWidget {
  const _ActionTextButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mdAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
          minWidth: 72,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: colors.primary),
              const SizedBox(height: 2),
              Text(
                label,
                style: textTheme.labelSmall?.copyWith(
                  color: colors.primaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyReviewView extends StatelessWidget {
  const _EmptyReviewView({required this.onOpenCamera});

  final VoidCallback onOpenCamera;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.document_scanner,
              size: 56,
              color: colors.secondaryText,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No pages scanned yet',
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Capture or import at least one page to review and export.',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.secondaryText,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: onOpenCamera,
              icon: const Icon(Symbols.photo_camera),
              label: const Text('Open Camera'),
            ),
          ],
        ),
      ),
    );
  }
}
