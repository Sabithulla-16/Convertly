# Convertly Decision Log

## 2026-12-01 – Shared `FileSaver` implementation (Platform Channel vs. Package)

- **Decision:** Implement Android saving, opening, and sharing via a small, project-owned Kotlin `MethodChannel` (`com.convertly.convertly_mobile/file_saver`) in `MainActivity.kt`, paired with standard `dart:io` streaming + `path_provider` (`getApplicationDocumentsDirectory`) on iOS and desktop.
- **Licence:** Project-owned (no additional third-party licence or pub.dev dependency).
- **Size cost:** ~6 KB of Kotlin source; 0 additional pub.dev packages; 0 added APK size beyond standard AndroidX `core` / `FileProvider` already included by Flutter.
- **Justification:**
  - Android 10+ (API 29+) requires `MediaStore.Downloads.EXTERNAL_CONTENT_URI` with `RELATIVE_PATH = "Download/Convertly"` and `IS_PENDING` so files appear immediately in the user's Downloads/Files app without any storage permission.
  - Android 9 and older (API <= 28) requires `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`), runtime permission handling, `StatFs` space checks, `MediaScannerConnection.scanFile`, and `FileProvider` (`${applicationId}.fileprovider`) for `ACTION_VIEW` / `ACTION_SEND` without `FileUriExposedException`.
  - Streaming in 64 KB chunks from a temp file ensures large PDFs/ZIPs are never loaded into memory, and `try/catch` guarantees any partially written MediaStore row or file is deleted on error.

## 2026-12-01 – Public folder name and casing (`Convertly`)

- **Decision:** Use **`Convertly`** (Title Case, matching the app's brand name) as the dedicated output folder on both platforms:
  - **Android:** `Download/Convertly` (displayed to users as `"Saved to Downloads/Convertly"`).
  - **iOS:** `Documents/Convertly` with `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` enabled in `Info.plist` (displayed to users as `"Saved in Files > Convertly"`).
- **Justification:** Consistent brand recognition across Android and iOS file managers, avoids cluttering the root Downloads folder, and keeps all converted, local-engine, and scanned outputs in one predictable location.

## 2026-12-01 – PDF to PNG/JPG page selection, output packaging, and thumbnail grid

- **Page count & thumbnail grid:** `pdfrx` is already bundled, so `PdfMetadataHelper` reads the PDF page count locally without uploading. We skipped adding a thumbnail grid inside the Setup/Options card to keep the existing `OptionsPanel` layout compact and memory-light; page selection uses `All pages` (default) and `Page range` (`PageRangeField`).
- **Output packaging:** Selecting 1 page outputs a single `.jpg` or `.png` file; selecting 2+ pages packages them into a `.zip` archive (`page_001.jpg`, ...).
- **Page cap:** Default cap is 50 pages per export (`LocalCapabilitiesCatalog` and `LocalPdfExportConverter.defaultMaxPages`).

## 2026-12-01 – Scanner design tokens & Stitch conflict resolution

| Token | Existing App Token | Scanner Spec / Stitch | Resolution |
|---|---|---|---|
| Light Border | `#D1FAE5` | `#E2E8F0` | Kept `#D1FAE5` (existing app token wins) |
| Dark Border | `#254536` | `#23382D` | Kept `#254536` (existing app token wins) |
| Dark Secondary | `#34D399` | `#064E3B` | Kept `#34D399` (existing app token wins) |
| Light Error | `#BA1A1A` | `#DC2626` | Kept `#BA1A1A` (existing app semantic color) |
| Dark Error | `#F87171` | `#F87171` | Matches |
| Light / Dark Success | (none) | `#16A34A` / `#22C55E` | Added to `AppColors` using exact spec values |
| Camera Scrim | (none) | Fixed black overlay | Added `cameraScrim = Color(0x99000000)` to `AppColors` |

## 2026-12-01 – Scanner architecture (Task 4 skipped per user; default stack chosen)

- **Camera & Detection:** `camera` (`^0.12.0+2`, BSD-3-Clause) + pure-Dart `GradientEdgeDetector` behind `EdgeDetector` interface (no heavy OpenCV binary, keeping APK delta minimal; swappable later).
- **Perspective & Filters:** `package:image` (`^4.3.0`, MIT, already bundled) `copyRectify`, `copyRotate`, and non-destructive filter/brightness/contrast pipeline in background isolates.
- **PDF & Image Export:** `pdf` (`^3.12.0`, Apache-2.0, already bundled) + `FileSaver` from Task 0.
- **Quality Presets:** Small (`1600 px`, Q70), Balanced (`2200 px`, Q82), High (`3000 px`, Q92); max `30` pages per session.

## 2026-12-01 – OpenCV Edge Detection (`opencv_dart`) & Fallback Chain

- **Choice:** `opencv_dart: ^2.2.2` (`dartcv4: ^2.2.2`, Apache-2.0) running on captured photos only in `Isolate.run` with a 6-second timeout.
- **Fallback chain:** `OpenCvEdgeDetector` (6 s timeout) -> `GradientEdgeDetector` (pure Dart) -> `ScanQuad.defaultInset` (4% inset). Detection always returns valid ordered corners (`TL, TR, BR, BL`) and never blocks the user.
- **Why:** Native OpenCV Canny + dilate + `findContours` + `approxPolyDP` handles angled/low-contrast documents far better than pure-Dart row/column projections, while running only on captured photos avoids live-stream battery/CPU overhead.
- **APK size impact (`arm64-v8a`):** `44.2 MB` before -> `55.1 MB` after (`+10.9 MB` added); R8 release build compiled cleanly.
- **Flash Auto behavior:** `FlashMode.auto` fires only when the camera hardware judges the scene dark; `FlashMode.always` is used for "On" and `FlashMode.off` for "Off". Flash mode is re-applied before `takePicture()` and after controller initialization/resume.

## 2026-12-01 – Scanner Home & Recent Scans (Replaces "no document history" for scanner only)

- **Decision:** Added `Scan` tab (`Home, Tools, Scan, Settings`) opening `ScannerHomeScreen` with a local JSON `ScanRecordStore` (latest 30 scans + cached first-page thumbnails, never uploaded, no cloud sync). Removing a record from Recent Scans never deletes the saved file.
- **UI Note:** Stitch had no `Scanner Home` screen, so `ScannerHomeScreen` was built strictly from existing `AppColors`, `AppSpacing`, `AppRadius`, `Card`, `FilledButton`, `OutlinedButton`, and `Symbols.*` tokens.

## 2026-12-01 – Streaming Single-Page PDF Build + LocalPdfOpsConverter.merge

- **Decision:** For multi-page PDF exports, `ScannerController.exportDocument` renders each page one at a time in an isolate, writes a temp single-page PDF (`export_page_<n>.pdf`) honoring `PdfPageSize` (`Auto`/`A4`/`Letter`), and merges them in a background isolate via `LocalPdfOpsConverter.merge` (using `LocalPdfOpsConverter` for `>= 2` pages, or saving the single-page PDF directly for 1 page).
- **Why:** Keeps peak RAM flat across 30-page documents while reusing the existing `LocalPdfOpsConverter.merge` engine. Top-level isolate helper functions (`_decodeDimensionsInIsolate`, `_mergePdfsInIsolate`) prevent Dart closures from capturing `ScannerController` / `_exportController` stream subscriptions.

## 2026-12-01 – Live Adjustments, 10 Filters, Revisioned Previews, and Corner Loupe

- **Live Brightness/Contrast:** Shared `ScanImageProcessor.brightnessContrastParams` / `brightnessContrastMatrix` drives both the instant `ColorFilter.matrix` GPU layer (every `onChanged`) and the CPU/export pixel pipeline. After `onChangeEnd` (or `150 ms` idle), a coalescing isolate render loop updates the preview and resets the matrix to identity to prevent double application.
- **New Filters (all 6 kept):** `Magic Color`, `Remove Shadows` (background division + re-level), `Sharpen` (unsharp mask), `Whiteboard`, `Receipt` (integral-image adaptive threshold), and `Warm` all produced distinct, useful results in pixel-level tests and were kept.
- **Revisioned Previews & Thumbnails:** `ScanPage.editRevision` increments on every save (`_preview_r<rev>.jpg`, `_thumb_r<rev>.jpg`), old `FileImage` entries are evicted from `ImageCache`, and `proxyPath` stays unedited so re-editing always starts from the uncropped proxy.
- **Crop Loupe:** Uses Flutter's `RawMagnifier` (`2.8x`, `108 dp`, `ExcludeSemantics`) with `computeCropLoupeLayout` clamping inside preview bounds and flipping below when near the top edge. Corner handles keep `48 dp` touch targets and semantics labels; arrow-key nudging was not added as the existing layout has no spare button row.

## 2026-12-01 – Custom-Painted Crop Loupe, `ValueNotifier` Drag State, and Open-Center Reticle

- **Decision:** Replaced `RawMagnifier` + full-screen `setState` in `ScannerCropScreen` with:
  - A `ValueNotifier<CropDragState>` driving a single `CropOverlayPainter` (using `PathFillType.evenOdd` + cached `Paint`/`Path`) inside a `RepaintBoundary`, 4 `48 dp` `Listener` hit targets, and a `RepaintBoundary`-isolated `CropLoupePainter`.
  - Pre-decoding the source `ui.Image` once on pointer down via `ui.instantiateImageCodec` (off the UI thread) and drawing with `canvas.drawImageRect` + `FilterQuality.low`, disposing on pointer release.
  - Replacing the solid `+` crosshair with an open-center reticle (12 dp clear gap radius, 4 outer ticks drawn with a 2.5 dp dark under-stroke and 1.25 dp light top stroke using `AppColors` tokens) and switching the dragged corner handle in the main view to a hollow ring (`24 dp` diameter, `0` fill) while keeping its `48 dp` hit target.
- **Why:** Eliminates per-move full-screen widget rebuilds, `RawMagnifier` live-tree backdrop magnification (which also magnified the thick corner handle), `Path.combine` allocations, and per-move `isValidConvex` validation, while keeping the exact corner pixel unobstructed.
