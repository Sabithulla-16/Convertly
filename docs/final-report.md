# Convertly Document Scanner Rework – Final Report

## 1. Bugs Found, Fixes, and Covering Tests

### ScannerHome Dark Mode Text & Top Header
- **Cause:** `AppTypography.buildTextTheme` (`mobile/lib/core/theme/app_typography.dart`) built from `GoogleFonts.interTextTheme()` without overriding `titleSmall`, so `textTheme.titleSmall` inherited light-theme dark text on dark-mode cards. `ScannerHomeScreen` also lacked the `BrandMark` + `Convertly` AppBar and `headlineLarge` header used on `HomeScreen`.
- **Fix:** Added `titleSmall` (`color: primaryText`) in `AppTypography.buildTextTheme`, set explicit `colors.primaryText` on recent-scan titles in `ScannerHomeScreen`, and updated `ScannerHomeScreen` AppBar (`BrandMark(size: 32)` + `Convertly`) and bold `Document Scanner` `headlineLarge` header.
- **Test:** `mobile/test/features/scanner/scanner_home_test.dart` (`ScannerHomeScreen renders empty, list, missing-file dialog in Light, Dark, and 200% text` asserts `AppColors.dark.primaryText` on dark mode file names and `Convertly` header).

### Task 1 – Brightness and Contrast Live Slider Updates
- **Cause:** `_schedulePreviewRender` in `ScannerCropScreen` restarted a 120 ms `Timer` on every `onChanged` event, so no render ran while dragging, and there was no GPU matrix preview layer.
- **Fix:**
  - Added shared `ScanImageProcessor.brightnessContrastParams`, `brightnessContrastMatrix`, and `applyBrightnessContrastChannel` so the GPU `ColorFilter.matrix` and CPU/export pixel pipeline share one exact formula.
  - Added instant `ColorFiltered` layer in `ScannerCropScreen` updated on every `onChanged` with zero isolate/IO/debounce.
  - Added a coalescing isolate render loop (`onChangeEnd` or 150 ms idle, at most one render in flight, skipping stale intermediate values) that swaps in the quality render with `gaplessPlayback: true` and resets the matrix to identity to prevent double application.
- **Tests:** `mobile/test/features/scanner/scanner_crop_test.dart` (`brightnessContrastMatrix matches applyBrightnessContrast pixel pipeline` and `Brightness slider updates ColorFilter immediately on drag, resets matrix after quality render, and coalesces renders`).

### Task 2 – Additional Filters & Lazy Cached Thumbnails
- **Kept Filters (all 6 kept):** `Magic Color`, `Remove Shadows`, `Sharpen`, `Whiteboard`, `Receipt`, and `Warm` (alongside `Original`, `Auto Enhance`, `B&W`, `Grayscale`). None were dropped because all 6 produced clear, distinct improvements on synthetic test images.
- **Fix:** Implemented all 6 filters in `ScanImageProcessor` (shared by preview, thumbnails, Apply to All Pages, and export), added lazy per-filter thumbnail loading invalidated on crop/rotation changes, and added `'${filter.label} filter'` semantics labels.
- **Tests:** `mobile/test/features/scanner/scanner_crop_test.dart` (`Pixel-level tests for Magic Color, Remove Shadows, Sharpen, Whiteboard, Receipt, and Warm` and `Filter selection persists to PageEdit and rotation invalidates filter thumbnails`).

### Task 3 – Review & Camera Strip Stale Image After Crop/Edit
- **Cause:** `ScannerReviewScreen` rendered the unedited `proxyPath`, `ScannerController.updatePageEdit` / `applyAppearanceToAllPages` overwrote the same `thumbPath` without evicting Flutter's `ImageCache`, and `RotatedBox` double-rotated edited thumbnails.
- **Fix:** Added `ScanPage.editRevision` and `editedPreviewPath`, `ScanImageProcessor.regeneratePreviewAndThumbnail`, `ImageCache.evict` on old paths, revisioned `ValueKey`s (`review_preview_<id>_r<rev>`, `review_thumb_<id>_r<rev>`, `cam_thumb_<id>_r<rev>`), and kept `proxyPath` unedited so re-editing always loads the uncropped proxy.
- **Tests:** `mobile/test/features/scanner/scanner_review_test.dart` (`updatePageEdit increments revision, changes preview/thumb paths, evicts ImageCache, and updates Review`).

### Task 4 – Crop Corner Magnifier (Loupe)
- **Fix:** Added `RawMagnifier` (`2.8x`, `108 dp`, `ExcludeSemantics`, `_LoupeCrosshairPainter`, emerald border) and `computeCropLoupeLayout` (above/side finger offset, top-edge flip below finger, bounds clamping, exact corner centering) in `ScannerCropScreen`.
- **Tests:** `mobile/test/features/scanner/scanner_crop_test.dart` (`computeCropLoupeLayout keeps loupe inside bounds, flips near top, and centers on corner` and `Crop corner loupe appears on drag start and disappears on release in Light, Dark, and 200% text`).
- **Accessibility note:** Arrow-key nudging for focused handles was not added as the existing layout has no spare button row; corner handles keep 48 dp hit targets and `Crop corner <n>` semantics labels.

## 2. Verification Results

- `flutter analyze`: **0 issues** (`No issues found!`).
- `flutter test`: **171 / 171 tests passed**.
- `flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com`: **Succeeded** (`498.8s`) — built `mobile/build/app/outputs/flutter-apk/app-release.apk` (`128.8 MB`).

## 3. Not Covered by Tests / Verify on a Real Phone

- Live hardware camera preview, `FlashMode.auto` / `always` / `off` in low light, and `takePicture` on physical devices.
- Touch-drag feel and visual clarity of `RawMagnifier` at 60 fps on real high-res document photos.
- OpenCV edge detection accuracy on real angled or shadowed documents.
- Native gallery multi-picker (`image_picker`), Android 13+ `Download/Convertly` open/share intents, and iOS `Documents/Convertly` (unverified on Windows).
