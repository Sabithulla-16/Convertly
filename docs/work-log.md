# Convertly Work Log

## Task 1: Fix ICO conversion output (2026-12-01)
- **Cause found:** `LocalImageConverter._encodeIco` in `mobile/lib/core/services/local_converters/local_image_converter.dart` wrote a single ICO entry (`img.encodeIco`) up to 256 px with `maintainAspect: true` (producing non-square entries for tall screenshots) and default nearest-neighbor resampling (blurry output).
- **Changes made:**
  - `mobile/lib/core/services/local_converters/local_image_converter.dart`: Rewrote `_encodeIco` to emit a multi-size PNG-compressed ICO container (`16, 32, 48, 64, 128, 256` px square entries) with `img.Interpolation.cubic` resampling, 32-bit RGBA alpha preservation, and three framing modes (`fit_transparent` default, `crop_square`, `fit_color` with White/Black/Emerald/Forest tokens).
  - `mobile/lib/features/tools/domain/tool_operation.dart` & `mobile/lib/features/setup/presentation/conversion_setup_screen.dart`: Added `ico_mode` and `ico_bg_color` under the existing collapsed `Options` row when target is `ico`, plus the one-line ICO note using the existing info-card style.
  - `mobile/test/core/services/local_ico_converter_test.dart`: Added unit tests verifying all 6 square sizes, transparent padding on tall inputs, `crop_square`, and `fit_color`.
- **Design compliance:** Reused `Card`, `Symbols.info`, `OptionsPanel`, and `AppSpacing` / `AppColors` tokens; no hex values in widgets.
- **Verify on a real phone:** Open a generated `.ico` from `Downloads/Convertly` in a viewer/Windows Explorer to confirm icon rendering.

## Task 2: Fix PDF to PNG/JPG page selection & output (2026-12-01)
- **Cause found:** `LocalPdfExportConverter.pdfToImages` rendered all pages unconditionally (ignoring `pages` / `page_mode`), always packaged into a `.zip` even for 1 page, hardcoded JPG quality `88`, had no password-protected PDF error mapping, and `ConversionSetupScreen` did not expose PDF-to-image options or set `action: 'images'`.
- **Changes made:**
  - `mobile/lib/core/services/local_converters/local_pdf_export_converter.dart`: Added `resolveSelectedPages` and `pdfToImagesFromPageCount` supporting `page_mode` (`all` vs `range` via `PageRangeParser`), 50-page cap, `dpi` (`72`/`150`/`300`), `quality`, single-image output for 1 page, ZIP output for 2+ pages, and `PdfPasswordError` mapping.
  - `mobile/lib/core/utils/pdf_metadata_helper.dart`: Added local PDF page-count reader via `pdfrx`.
  - `mobile/lib/features/tools/domain/tool_operation.dart`, `conversion_setup_screen.dart`, `tool_operation_screen.dart`: Added `pdfToPngOptions` / `pdfToJpgOptions`, page count display, `PageRangeField` validation, and `action: 'images'` routing.
  - `mobile/lib/domain/models/tool_execution_class.dart`: Set `maxPages: 50` for `op:images:pdf->jpg` and `op:images:pdf->png`.
  - `mobile/test/core/services/local_pdf_to_images_test.dart`: Added tests for single page, range `"1-3, 5"`, all pages, invalid range, >50 page cap, and light/dark widget test.
- **Design compliance:** Reused `OptionsPanel`, `PageRangeField`, and existing `ConversionSetupScreen` collapsed Options card; no new hex colors.
- **Verify on a real phone:** Convert a multi-page PDF to JPG/PNG with a page range and confirm the ZIP / single image opens from `Downloads/Convertly`.

## Task 3: Move image-to-WebP to local engine with server fallback (2026-12-01)
- **Cause found:** `LocalCapabilitiesCatalog` listed `webp` as Class A, but `LocalConvertersRegistry` skipped `dst == 'webp'`, causing `EngineRouter` to route all `->webp` conversions to `RemoteEngine`.
- **Changes made:**
  - `mobile/pubspec.yaml`: Added `flutter_image_compress: ^2.5.1` (MIT).
  - `mobile/lib/core/services/local_engine.dart`: Passed `RootIsolateToken.instance` into the worker isolate and initialized `BackgroundIsolateBinaryMessenger` so `flutter_image_compress` works inside `LocalEngine`.
  - `mobile/lib/core/services/local_converters/local_image_converter.dart` & `local_converters_registry.dart`: Registered `src->webp` locally and implemented `_encodeWebp` via `FlutterImageCompress.compressWithFile(..., format: CompressFormat.webp)`.
  - `mobile/lib/core/services/conversion_controller.dart`: Added automatic fallback to `RemoteEngine` if local WebP encoding fails and the server supports the pair.
  - `mobile/test/core/services/local_webp_converter_test.dart`: Added tests for local registry, WebP output validity + temp cleanup, and `ConversionController` fallback to `RemoteEngine`.
- **Platform status:** Android WebP encoding via `flutter_image_compress` is **assumed** (not run on emulator per user instruction); iOS WebP encoding is **unverified on iOS** with automatic server fallback kept active.
- **Verify on a real phone:** Convert a PNG/JPG to WebP offline on Android and confirm it opens from `Downloads/Convertly`; test on iOS.

## Task 5: Document Scanner foundation, routes, and entry points (2026-12-01)
- **Changes made:**
  - `mobile/lib/core/theme/app_colors.dart`: Added `success` (`#16A34A` light / `#22C55E` dark) and `cameraScrim` (`#99000000`) theme tokens; documented Stitch vs app token resolution in `docs/decision-log.md`.
  - `mobile/lib/features/scanner/domain/scan_models.dart`: Added `ScanLimits` (`maxPages = 30`, quality presets), `ScanQualityPreset`, `PdfPageSize`, `ScanExportFormat`, `ScanFilter`, `ScanPoint`, `ScanQuad`, `PageEdit`, `ScanPage`, `ScanSession`, `ExportOptions`, and sealed `ScannerSessionState` / `ScanExportState`.
  - `mobile/lib/features/scanner/data/scan_session_storage.dart`: Per-session temp cache directory, background-isolate proxy (~1200 px) & thumb (~240 px) generation, and startup `cleanupOrphanedSessions()` wired in `main.dart`.
  - `mobile/lib/features/scanner/application/edge_detector.dart` & `scan_image_processor.dart`: `EdgeDetector` interface + `GradientEdgeDetector`, non-destructive `PageEdit` pipeline (`copyRectify`, rotation, 4 filters, brightness/contrast), and `pdf` builder.
  - `mobile/lib/features/scanner/application/scanner_controller.dart` & `scanner_providers.dart`: Session management, 30-page cap, `applyAppearanceToAllPages`, and `FileSaver`-backed export.
  - `mobile/lib/routing/app_router.dart`, `home_screen.dart`, `tools_screen.dart`, `docs/convertly-ui-spec.md`: Added 5 typed scanner routes and offline-always "Document Scanner" entry points on Home Quick Tools and Tools.
  - `mobile/test/features/scanner/scanner_foundation_test.dart`: Added unit tests for `ScanQuad`, `PageEdit`, orphan cleanup, and full session->export->cleanup flow.

## Task 6: Screen 1 – Scanner Camera (2026-12-01)
- **Changes made:**
  - `mobile/android/app/src/main/kotlin/com/convertly/convertly_mobile/MainActivity.kt`: Added `openAppSettings` method channel call for permanently denied camera permissions.
  - `mobile/lib/features/scanner/presentation/scanner_camera_screen.dart`: Built Screen 1 with `CameraController` lifecycle management, throttled `startImageStream` edge detection, `AutoCaptureTracker` (~1 s stability + 2 s cooldown, persisted toggle), Flash Auto/On/Off, multi-image gallery import, emerald quad overlay + scrim (`AppColors.cameraScrim`), and permission/unavailable/processing states.
  - `mobile/test/features/scanner/scanner_camera_test.dart`: Added tests for `AutoCaptureTracker`, `GradientEdgeDetector`, and widget tests for permission & detection states in Light, Dark, and 200% text scale.
- **Design compliance:** Built strictly with `AppColors`, `AppSpacing`, `AppRadius`, `Symbols.*`, 48 dp+ targets, and `Semantics` labels.
- **Verify on a real phone:** Live camera preview, auto-capture in low light, torch toggle, and permission denial/settings flow.

## Task 7: Screen 2 – Scan Review (2026-12-01)
- **Changes made:**
  - `mobile/lib/features/scanner/presentation/scanner_review_screen.dart`: Built Screen 2 with `"Review Scans"` + `"N pages"` header, aspect-ratio page preview with `"Page X of Y"` badge, horizontal `ReorderableListView` thumbnail strip, accessible Move Left / Move Right buttons, per-thumbnail delete with `SemanticsService.sendAnnouncement`, empty review state, and bottom actions (`Add Page`, `Retake`, `Edit Page`, `Continue`).
  - `mobile/test/features/scanner/scanner_review_test.dart`: Added widget tests for empty state, multi-page preview, and Light/Dark parity.
- **Design compliance:** Used `AppColors`, `AppSpacing`, `AppRadius`, `Symbols.*`, and 48 dp touch targets.

## Task 8, 9 & 10: Screens 3, 4 & 5 – Crop/Edit, Save/Export, and Export Success (2026-12-01)
- **Changes made:**
  - `mobile/lib/features/scanner/presentation/scanner_crop_screen.dart`: Built Screen 3 with 4 draggable convex-constrained corner handles (48 dp targets), Auto Crop, Full Image, Rotate Left/Right, 4 filter preview thumbnails (`Original`, `Auto Enhance`, `B&W`, `Grayscale`), Brightness/Contrast sliders, Apply to All Pages, and Save Changes.
  - `mobile/lib/features/scanner/presentation/scanner_export_screen.dart`: Built Screen 4 with editable `Scan YYYY-MM-DD` name, PDF & Image (`JPG`/`PNG`) format cards, `Small`/`Balanced`/`High` quality chips, expandable PDF Page Size (`Auto`/`A4`/`Letter`), estimated size, real page progress + cancel, and `FileSaver`-backed export.
  - `mobile/lib/features/scanner/presentation/scanner_success_screen.dart`: Built Screen 5 with `Document Saved`, file details + save location, `Share Document`, `Open Document`, and `Scan Another Document`.
  - `mobile/test/features/scanner/scanner_crop_test.dart` & `scanner_export_success_test.dart`: Added unit & Light/Dark/200% text widget tests.

## Task 11, 12 & 13: Hardening, Privacy/Docs, and Final Verification (2026-12-01)
- **Changes made:**
  - `mobile/android/app/src/main/AndroidManifest.xml` & `mobile/ios/Runner/Info.plist`: Added `CAMERA` permission + `android.hardware.camera` (`required="false"`), and `NSCameraUsageDescription` / updated `NSPhotoLibraryUsageDescription`.
  - `docs/convertly-legal-content.md` & `mobile/lib/core/constants/legal_content.dart`: Updated About & Privacy Policy for on-device Document Scanner (no uploads, camera used only for scanning, saved to `Convertly` folder).
  - `docs/convertly-release-checklist.md`: Updated permissions and Document Scanner checklist items.
  - `docs/final-report.md`: Produced final summary, decision log highlights, and physical-device verification checklist.

## Task 1 (Rework): OpenCV Edge Detection on Captured Photos (2026-12-01)
- **Changes made:**
  - `mobile/pubspec.yaml`: Added `opencv_dart: ^2.2.2` (Apache-2.0).
  - `mobile/lib/features/scanner/domain/scan_models.dart`: Added `ScanQuad.defaultInset` (4% inset fallback) and `ScanQuad.orderCorners` factory.
  - `mobile/lib/features/scanner/application/edge_detector.dart`: Replaced `EdgeDetector` with captured-photo-only `detectFromFile(String)` returning non-null `ScanQuad`; implemented `OpenCvEdgeDetector` (EXIF-baked, ~900 px long edge, grayscale, Gaussian blur, Canny, dilate, `findContours`, `approxPolyDP`, 6 s isolate timeout, fallback to `GradientEdgeDetector` -> `ScanQuad.defaultInset`).
  - `mobile/lib/features/scanner/application/scanner_providers.dart` & `scanner_controller.dart`: Wired `OpenCvEdgeDetector` as default `edgeDetectorProvider`.
  - `mobile/test/features/scanner/opencv_edge_detector_test.dart`: Added tests for plain page, rotated page, blank/corrupt fallback, `orderCorners`, timeout fallback, and full fallback chain.

## Task 2 (Rework): Camera Screen Fixes (2026-12-01)
- **Causes found:**
  1. `_capturePhoto` previously used `FlashMode.torch` instead of `FlashMode.always` and did not re-apply flash before `takePicture`.
  2. Bottom bar `Row(mainAxisAlignment: spaceBetween)` shifted the capture button left when the right-side counter/Review button appeared.
  3. Live image stream + `AutoCaptureTracker` + missing `takePicture` / `ingestImage` timeouts risked stuck processing states.
- **Changes made:**
  - `mobile/lib/features/scanner/application/scanner_controller.dart`: Removed `autoCaptureEnabled` / `setAutoCaptureEnabled`, added 12 s `ingestImage` timeout, changed `addPageFromFile` to return `ScanPage?`, added `discardPageById`, and deleted temp files in `removePageAt`.
  - `mobile/lib/features/scanner/presentation/scanner_camera_screen.dart`: Removed live detection overlay/scrim/stream/auto-capture; introduced `ScannerCameraAdapter`; centered capture button in a fixed `Stack`; re-applied `FlashMode` (`auto`/`always`/`off`) before `takePicture`; added auto-scrolling bottom page strip with 48 dp remove targets; added 10 s `takePicture` timeout and Retry banner; navigated directly to Crop & Edit after capture.
  - `mobile/test/features/scanner/scanner_camera_test.dart`: Added tests for flash ordering + capture -> Crop navigation + error reset, capture button horizontal centering at 0/1/30 pages and 1x/2x text scale, and permission states in Light/Dark.

## Task 3 & Task 4 (Rework): Crop & Edit Filters + Multi-Image Gallery Queue (2026-12-01)
- **Causes found (filters):** `ScannerCropScreen` displayed `proxyFile` directly instead of rendering `_edit` (`filter`, `brightness`, `contrast`), and `applyAppearanceToAllPages` did not regenerate thumbnails.
- **Changes made:**
  - `mobile/lib/features/scanner/application/scan_image_processor.dart`: Implemented pixel-accurate `Original`, `Grayscale` (luminance), `Black & White` (Otsu optimal threshold), `Auto Enhance` (1% percentile histogram stretch + mild contrast), and `Brightness`/`Contrast`; added `renderPreviewJpeg` (live proxy render without cropping away corner handles) and `regenerateThumbnail`.
  - `mobile/lib/features/scanner/application/scanner_controller.dart`: Updated `updatePageEdit` & `applyAppearanceToAllPages` to regenerate thumbnails on disk.
  - `mobile/lib/features/scanner/presentation/scanner_crop_screen.dart` & `scanner_camera_screen.dart` & `app_router.dart`: Added debounced (120 ms) live isolate preview with stale-render cancellation, `isNew` back-discard confirmation, gallery queue progress (`Photo X of Y`) and stop-import confirmation, and 30-page capacity skip feedback.
  - `mobile/test/features/scanner/scanner_crop_test.dart`: Added pixel-level assertions for all 4 filters, brightness, contrast, `applyAppearanceToAllPages` thumbnail regeneration, and Light/Dark/200% text widget tests.

## Task 5 (Rework): Scanner Home & Scan Bottom Nav Tab (2026-12-01)
- **Changes made:**
  - `mobile/lib/features/scanner/domain/scan_record.dart` & `data/scan_record_store.dart`: Added `ScanRecord` and local JSON `ScanRecordStore` (30-item cap, thumbnail caching/cleanup, corrupt-JSON resilience).
  - `mobile/lib/features/scanner/application/scanner_providers.dart` & `scanner_controller.dart`: Added `recentScansProvider` and auto-recorded saved scans on export.
  - `mobile/lib/features/scanner/presentation/scanner_home_screen.dart`: Built `ScannerHomeScreen` with `Scan with Camera`, `Upload from Gallery`, `Recent scans` list, Open/Share/Remove menu, and missing-file recovery dialog.
  - `mobile/lib/features/shell/presentation/main_shell_screen.dart`, `app_router.dart`, `home_screen.dart`, `tools_screen.dart`: Added 4th `Scan` bottom navigation destination and updated Quick Tools / Tools entry points to open `ScannerHomeScreen`.
  - `mobile/test/features/scanner/scanner_home_test.dart`: Added unit + widget tests for `ScanRecordStore` and `ScannerHomeScreen`.

## Task 6 (Rework): Save Document Lag/ANR Fix & Streaming PDF Merge (2026-12-01)
- **Causes found:**
  1. `ScannerController.exportDocument` previously held all encoded `pdfPages` in memory and built the entire PDF in a single `buildPdf` call.
  2. `Isolate.run` closures inside `ScannerController.exportDocument` implicitly captured `this` (`ScannerController`), which failed with `Illegal argument in isolate message: _BroadcastSubscription` whenever `exportStream` had an active listener.
  3. `ScannerExportScreen` triggered size estimation immediately in `initState` without debounce, rebuilt the entire `ListView` on every filename keystroke (`onChanged: (_) => setState(() {})`), and called `setState` unthrottled on every `ScanExportInProgress` event.
- **Changes made:**
  - `mobile/lib/features/scanner/application/scanner_controller.dart`: Processed PDF pages one at a time from originals in background isolates into temp single-page PDFs on disk, merged multi-page PDFs via top-level `_mergePdfsInIsolate` (`LocalPdfOpsConverter.merge`), extracted top-level `_decodeDimensionsInIsolate` to avoid capturing `this`, added injectable `estimateRunner` for testing, and cleaned up all temp export files in `finally` on success, failure, and cancellation (preserving `session.pages` on failure/cancel).
  - `mobile/lib/features/scanner/presentation/scanner_export_screen.dart`: Debounced `_scheduleEstimate()` (250 ms) with stale-generation cancellation, replaced full-screen `setState` on filename typing and progress ticks with `ValueListenableBuilder` (`_nameController`, `_estimatedBytesNotifier`, `_progressNotifier` inside `RepaintBoundary`), and throttled progress UI updates to at most ~5/sec (>= 200 ms).
  - `mobile/test/features/scanner/scanner_export_success_test.dart`: Added tests for 10-page PDF export + merge + temp cleanup, mid-export cancellation + session preservation + temp cleanup, and debounced size estimation without re-estimating on filename edits (6/6 passing).

## Task 7 (Rework): Privacy/Docs Update, Dead Code Check & Final Verification (2026-12-01)
- **Changes made:**
  - `docs/convertly-legal-content.md` & `mobile/lib/core/constants/legal_content.dart`: Documented that the recent scans list (file names, page counts, sizes, timestamps, and first-page thumbnails) is stored on-device only, never uploaded, and deleted on removal or app uninstall.
  - `docs/convertly-ui-spec.md` & `docs/convertly-release-checklist.md`: Updated Section 6 (Document Scanner flow with `Scan` tab & `ScannerHomeScreen`) and Section 12 (Rework notes: `opencv_dart`, APK size delta, physical-device checks).
  - `mobile/test/features/scanner/scanner_camera_test.dart`: Replaced fixed `120 ms` delay with deterministic polling for isolate completion under parallel test load.
  - `docs/final-report.md`: Written with task summaries, verification results, and physical-device checklist.
- **Dead code check:** `Select-String` over `mobile/lib/features/scanner/**/*.dart` for `AutoCaptureTracker|startImageStream` returned 0 matches.
- **Verification:**
  - `flutter analyze`: 0 issues (`No issues found!`).
  - `flutter test`: 164 / 164 tests passed.
  - `flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com`: Built `mobile/build/app/outputs/flutter-apk/app-release.apk` (`128.6 MB`).

## ScannerHome Dark Mode Fix & Tasks 1–5 (2026-12-01)
- **ScannerHome UI fixes:**
  - **Cause:** `AppTypography.buildTextTheme` did not override `titleSmall`, so `textTheme.titleSmall` inherited light-theme dark text on dark-mode cards. `ScannerHomeScreen` also lacked the `BrandMark` + `Convertly` AppBar and `headlineLarge` header used on `HomeScreen`.
  - **Fix:** Added `titleSmall` (`color: primaryText`) in `mobile/lib/core/theme/app_typography.dart`, updated `ScannerHomeScreen` AppBar (`BrandMark` + `Convertly`) and bold `Document Scanner` `headlineLarge` header, and set explicit `colors.primaryText` on recent-scan titles. Covered in `scanner_home_test.dart`.
- **Task 1 (Live Brightness & Contrast):**
  - **Cause:** `_schedulePreviewRender` restarted a 120 ms `Timer` on every `onChanged`, preventing renders during drag, and had no GPU matrix layer.
  - **Fix:** Shared `brightnessContrastParams` / `brightnessContrastMatrix` in `ScanImageProcessor`, added instant `ColorFiltered` GPU layer on every `onChanged`, and added a coalescing quality render loop (`onChangeEnd` / 150 ms) that resets the matrix to identity after baking. Covered in `scanner_crop_test.dart`.
- **Task 2 (More Filters):**
  - **Fix:** Added `magicColor`, `removeShadows`, `sharpen`, `whiteboard`, `receipt`, and `warm` to `ScanFilter` and `ScanImageProcessor`, plus lazy cached filter thumbnails invalidated on crop/rotation and screen-reader labels. All 6 filters passed pixel-level assertions in `scanner_crop_test.dart`.
- **Task 3 (Review & Camera Strip Stale Image Fix):**
  - **Cause:** `ScannerReviewScreen` read unedited `proxyPath` directly, `regenerateThumbnail` overwrote the same `thumbPath` without `ImageCache` eviction, and `RotatedBox` double-rotated edited thumbnails.
  - **Fix:** Added `ScanPage.editRevision` and `editedPreviewPath`, `ScanImageProcessor.regeneratePreviewAndThumbnail`, `ImageCache.evict`, and revisioned `ValueKey`s across Review and Camera strip. Covered in `scanner_review_test.dart`.
- **Task 4 (Crop Corner Magnifier):**
  - **Fix:** Added `RawMagnifier` (`2.8x`, `108 dp`, `ExcludeSemantics`, `_LoupeCrosshairPainter`) and `computeCropLoupeLayout` (top-edge flip, bounds clamping, exact corner centering) in `ScannerCropScreen`. Covered in `scanner_crop_test.dart`.
- **Verification:**
  - `flutter analyze`: 0 issues (`No issues found!`).
  - `flutter test`: 171 / 171 tests passed.
  - `flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com`: Built `mobile/build/app/outputs/flutter-apk/app-release.apk` (`128.8 MB`).




## Crop Drag Performance & Open-Center Reticle (2026-12-01)
- **Cause found:**
  1. `ScannerCropScreen` called `setState` on `onPanStart`, `onPanUpdate` (`_updateCorner` -> `_updateEdit`), `onPanEnd`, and `onPanCancel`, rebuilding the entire screen (preview image, toolbar, filter `ListView`, sliders, and bottom buttons) on every pointer move.
  2. `RawMagnifier` scaled the live widget tree (including the `CustomPaint` quad and thick corner handle) without `RepaintBoundary`s.
  3. `_CropQuadPainter` allocated `Paint`s and ran `Path.combine(PathOperation.difference, ...)` on every frame, and `_updateCorner` ran `isValidConvex` on every pointer move.
  4. `_LoupeCrosshairPainter` drew a solid `+` crosshair over the center pixel, and the active corner handle used an opaque `onPrimary` fill.
- **Changes made:**
  - `mobile/lib/features/scanner/presentation/scanner_crop_screen.dart`: Moved drag state into `ValueNotifier<CropDragState>` with direct `Listener` pointer events; unified scrim, quad outline, and 4 handles into `CropOverlayPainter` (`PathFillType.evenOdd`, cached `Paint`/`Path`, `RepaintBoundary`, hollow ring for active handle, `isValidConvex` deferred to drag end); replaced `RawMagnifier` with `CropLoupePainter` (`RepaintBoundary`, `ui.Image` decoded once per drag via `ui.instantiateImageCodec` + `drawImageRect` with `FilterQuality.low`, 12 dp open-center reticle with dual dark/light strokes, semi-transparent outgoing edges).
  - `mobile/test/features/scanner/scanner_crop_test.dart`: Added 5 tests covering 0 rebuilds of toolbar/filter row/sliders over 100 drag moves, single-decode loupe loading per drag, `shouldRepaint` returning `false` when unchanged, pixel-level open-center gap + dual dark/light reticle ticks, and hollow active handle during drag / filled on release.
  - `docs/convertly-scanner-spec.md`, `docs/convertly-ui-spec.md`, `docs/decision-log.md`, `docs/final-report.md`: Updated specs, decisions, and final report.
- **Definition of done:** `flutter analyze` clean (0 issues), full `flutter test` green, and `flutter build apk --release` compiles. Real device frame rate during drag is **not covered by tests**.
- **Design compliance:** Reused `AppColors`, `AppSpacing`, `AppRadius`, `48 dp` hit targets, and `CropLoupePainter` tokens; no hex values in widgets, no gradients/glow, Light & Dark parity preserved.
