> **v1.0.0 Release Mode (Offline / Local-Only):** Convertly v1.0.0 runs 100% offline (`SERVER_TOOLS=false`). Document Scanner captures, OpenCV edge detection, filters, and PDF/image exports all run strictly on-device with no network permission or uploads.

You are continuing work on the Convertly Flutter app (existing architecture: Riverpod, go_router, dio, DTO/domain separation; existing design tokens, fonts and Material Symbols Outlined icons; backend on Render, optional local engine). Read docs/convertly-ui-spec.md, docs/convertly-release-checklist.md, docs/convertly-legal-content.md and docs/convertly-scanner-spec.md (the scanner designs, made in Stitch) before starting.

# 0. OPERATING MODE (applies to every task)
- Work task by task in the order below. Finish each task completely (code, tests, docs), report it, then START THE NEXT TASK IMMEDIATELY. Do NOT wait for my approval between tasks.
- Anything that would normally need my approval is decided by the default rules in this prompt. Record each decision in docs/decision-log.md (decision, options considered, why, how to change it later) and continue.
- Stop only for a HARD BLOCKER: the project cannot build or run; a device or credential is missing and nothing can be verified; a licence problem has no workable alternative; or a backend change is required that I must deploy. For a blocker, skip only the dependent sub-task, implement the app side so it degrades gracefully, list the exact backend change needed, and continue with the other tasks.
- After each task write a report in chat AND append it to docs/work-log.md: cause found (for fixes) or plan (for features), changed files, tests added and results, Definition of done checklist, design compliance (tokens used, any deviation and why), and anything I must verify on a physical phone.
- Run flutter analyze, tests and a debug build after each task. Fix failures before moving on. No dead code, no commented-out code, no TODOs left without an entry in the work log.
- If an emulator cannot test something (live camera detection, HEIC, iOS behavior), say so clearly in the report ("measured" versus "assumed") and list it under "Verify on a real phone". Never claim something works if it was not run.
- Keep the app version at 1.0.0+1 unless I say otherwise.

# 1. DESIGN PRESERVATION (hard rules)
- Source of truth for visuals, in order: (1) the existing app tokens and widgets already in the codebase (AppColors ThemeExtension, typography scale, spacing and radius constants, component themes, existing reusable widgets such as file card, option rows, chips, error views, result layout), (2) the Stitch screens and docs/convertly-scanner-spec.md for the scanner layouts, (3) Material 3 neutral defaults only where nothing else says anything.
- Reuse existing widgets and patterns instead of building look-alikes. New components must be built only from existing tokens.
- Token conflicts: the scanner spec lists some values that differ from the app's tokens (for example Border #E2E8F0 light and #23382D dark, dark Secondary #064E3B). The EXISTING app tokens win. For Success and Error, use the app's existing semantic colors; if none exist, add them to AppColors using exactly the scanner spec values (light Success #16A34A, Error #DC2626; dark Success #22C55E, Error #F87171). Put a table of every difference in docs/decision-log.md.
- No hex values inside widgets; no gradients, glow, neon, heavy glassmorphism, decorative illustrations, emoji icons, or invented copy. The camera overlay scrim must come from a token (black at a fixed opacity defined once in the theme).
- Light and dark layouts are identical; only colors change. 48 dp touch targets, text scale up to 200% without clipping, Semantics labels on every icon-only control, reduced motion respected, AA contrast verified numerically (report the numbers), safe areas and keyboard insets correct.
- Use the Stitch MCP to fetch each scanner screen before building it. Match layout, spacing and icon placement. If Stitch and the spec text disagree, follow Stitch for layout and the spec text for behavior, and log it.

# 2. FIX TASKS (do these first)

## Task 1: ICO output looks broken
Symptom: a tall phone screenshot converted to ICO becomes a blurry, tiny image inside a black square.
1. Investigate and report the ACTUAL cause (which engine produces ICO, sizes written, resampling filter, how non-square images are handled, alpha, padding color).
2. Fix in whichever engine produces ICO today (backend or local):
   - Write a multi-size ICO containing 16, 32, 48, 64, 128 and 256 px images, using high-quality resampling (Lanczos or equivalent), PNG-compressed entries for 256 px, premultiplied or straight alpha handled correctly.
   - Non-square input: three modes, default "Fit with transparent padding", plus "Crop to center square" and "Fit on a background color" (color choice limited to a small set of existing tokens). Put them under the existing collapsed "Options" row on Setup, shown only when the target is ICO.
   - Add a one-line note on Setup for ICO: "ICO is for icons up to 256 px. PNG is better for photos and screenshots." (reuse the existing info-note style).
   - If the backend needs a new option field, implement it as optional and backward compatible, and list the exact backend change.
3. Tests: open the produced ICO and assert the list of sizes, that each entry is square, that transparency survives, that a tall screenshot fits with padding and is not cropped in the default mode, and that crop mode produces a centered square.

## Task 2: PDF to PNG/JPG converts only page 1
1. Find the cause (no page option sent, backend default, the app downloading only the first output, or both) and report it.
2. Fix:
   - After the PDF is chosen, show the page count (local PDF reader if one exists in the app; otherwise from the backend). If neither exists, list the exact backend change (a page count returned after upload) and use syntax-only validation meanwhile.
   - Page selection under the existing Options row: All pages (default), Page range (reuse PageRangeField and its validation, for example "1-3, 5"), and a thumbnail grid ONLY if a PDF renderer is already available without adding a new heavy dependency. Otherwise skip the grid and log the decision.
   - Options: resolution (default 150 DPI, choices from a small set, with a hard cap) and JPG quality (default 85), shown only for the matching target.
   - Output: one page gives one image; several pages give a ZIP (default decision, logged). Result must offer download and share for the ZIP, with the file name, page count and size shown.
   - Safety: page cap (default 50), render one page at a time, friendly errors for too many pages and for password-protected PDFs.
3. Tests: single page, range, all pages, invalid range, over the cap, ZIP contents and image count, and a widget test of the options UI in light and dark.

## Task 3: WebP and the server
1. Report whether image-to-WebP currently runs on the backend or on the device.
2. If it runs on the server and the local engine exists, move it to the local engine using flutter_image_compress; if the local engine does not exist yet, add it to docs/local-capability-matrix.md as a local candidate and leave a clear note. Verify WebP encoding on Android (measured). For iOS, verify if a device or simulator is available; otherwise mark "unverified on iOS" and keep the server as the fallback there. Add the fallback logic so a failed local WebP encode retries on the server when online.
3. Tests for WebP output validity (opens, correct dimensions) and for the fallback path.

# 3. DOCUMENT SCANNER TASKS

Scope and product rules (from docs/convertly-scanner-spec.md): offline, on-device, no upload, no login, no history or cloud, no OCR, no PDF password, no signatures or annotations, no invented features. The original photo is preserved until the user confirms the final save. All five screens plus the required states (camera permission not granted, camera initializing, no document detected, document detected, image being processed, empty review, multiple pages, export in progress, export successful, export failed, storage unavailable) must exist, with friendly messages and a recovery action each.

## Task 4: Feasibility spike and decisions (fast, no waiting)
Build small harnesses and measure on a real or emulated device. Report what was MEASURED versus ASSUMED. Check package licences (state each) and the APK/AAB size added (arm64).
A. Capture and live edge detection. The designed Screen 1 is a CUSTOM camera with a live outline, so a platform scanner with its own camera UI cannot match it. Evaluate and choose by this ladder, taking the first option that works:
   1. camera package preview + live detection on downscaled frames in a background isolate (candidates: an OpenCV-based plugin such as opencv_dart, or a lightweight custom edge/contour approach). Acceptance: at least about 8 detection updates per second on a mid-range phone, no UI jank, size cost under about 15 MB per ABI.
   2. camera package preview with detection run only on the captured photo (no live outline; show the detected outline right after capture and in the crop screen). Log this as a deviation from the design.
   3. A platform scanner (ML Kit document scanner on Android, VisionKit on iOS) for capture + detection, with our own Review, Edit and Save screens. Log this as a deviation from Screen 1.
   Choose the best option, log it, and implement it. Keep detection behind an interface (EdgeDetector) so it can be swapped.
B. Original image access: confirm the chosen path gives the FULL original photo plus corner coordinates (needed so the crop can be re-adjusted without quality loss). If a path returns only a cropped page, do not use it for the crop screen.
C. Perspective correction and image processing: evaluate the image package (for example its rectify/perspective function) versus OpenCV versus native; choose the one that is correct and fast enough for a 12 MP photo in an isolate (target under about 2 s per page on a mid-range phone), with memory staying bounded.
D. Filters: Original, Auto Enhance, Black & White, Grayscale, plus brightness and contrast, implemented as a non-destructive pipeline. Judge quality on 5 sample documents (printed text, handwritten note, receipt, whiteboard, colored page) and report.
E. Permissions and fallback: camera permission flow (permission_handler or the camera plugin's own), behavior when denied or permanently denied, no-camera devices, and a Gallery-only fallback.
F. Output: PDF building with the pdf package (page sizes Auto, A4, Letter), JPG and PNG export, memory with 30 pages.
Deliver docs/scanner-spike.md with a table (item, chosen approach, measured numbers, size added, licence, risks) and update docs/decision-log.md. Then continue.

## Task 5: Foundation
- Feature-first folder features/scanner/{presentation,application,domain,data} with typed routes for the five screens and one nested flow (back stack behaves correctly; back from Review returns to Camera without losing pages; leaving the flow asks for confirmation if unsaved pages exist).
- Domain: ScanSession (pages, limits), ScanPage (id, originalPath, proxyPath, thumbPath, PageEdit), PageEdit (corners, rotation, filter, brightness, contrast, isAutoCrop), ExportOptions (name, format pdf|jpg|png, quality small|balanced|high, pageSize auto|a4|letter). Sealed state classes for the session and export. Pure Dart logic with unit tests.
- Storage: a per-session temp directory in the app cache; originals kept on disk, proxies (about 1200 px) for preview, thumbnails for the strip; never hold full-size images in memory; a startup sweep that deletes orphaned session folders; cleanup on save, discard and cancel.
- Limits as constants: max 30 pages per session with a friendly message; quality presets in one place (default Small about 1600 px long edge and JPEG quality 70, Balanced about 2200 px and 82, High about 3000 px and 92; adjust if the spike says otherwise and log it).
- All heavy work (detection, warp, filters, encoding, PDF building) runs in isolates and is cancellable. Use the existing haptics helper.
- Entry points: add a "Document Scanner" tile to Home Quick Tools and to the Tools screen, built from the existing card component and icon style. It works offline (never locked). Add the scanner to docs/convertly-ui-spec.md (screens, flow, entry points).

## Task 6: Screen 1, Scanner Camera
Build exactly to the Stitch screen and the spec: top bar (back, "Document Scanner", flash Auto/On/Off, gallery import), large preview, thin emerald outline with four corner indicators and a dimmed outside area, status message ("Document detected" or "Position your document inside the frame"), bottom controls (gallery shortcut, large circular capture button as the primary focus, multi-page indicator, auto-capture status, page counter, a clear way to finish and go to Review).
- Auto-capture: when a document is detected and stable for about 1 second, capture once, with a short cooldown to avoid duplicate captures. The auto-capture indicator toggles it on and off (default on, persisted silently in local settings). Tap capture always works.
- Gallery import: multi-select images, run the same detection to set initial corners; fall back to the full image if none are found.
- Handle EXIF orientation, camera lifecycle (pause and resume), low memory, torch availability, and permission states (not granted with a clear explanation and a Grant button; permanently denied with an Open Settings button; initializing; no document detected; processing).
- Performance: frame analysis throttled, never blocks the UI thread.
- Tests: state tests for capture and auto-capture timing, widget tests for permission and detection states (light, dark, 200% text), and a test using recorded or sample frames for the detector.

## Task 7: Screen 2, Scan Review
Large page preview keeping aspect ratio and a page-number indicator, horizontal thumbnail strip with the selected page highlighted, drag-and-drop reorder PLUS move-left/move-right alternatives for accessibility, per-thumbnail delete with an accessible label, bottom actions Add Page, Retake, Edit Page, Continue. Title "Review Scans" with "N pages". Empty review state. Announce order changes and deletions to screen readers. Deleting the last page returns to the camera. Retake replaces only that page and keeps its position.

## Task 8: Screen 3, Crop and Edit
Large preview with four draggable corner handles (48 dp touch targets; active handle switches to a hollow ring during drag so pixels under the finger stay visible), circular loupe magnifier (`2.8x`, 108 dp, pre-decoded `ui.Image` with open-center 12 dp reticle and dual dark/light tick strokes, top-edge flip), visible crop boundary, Reset to Auto Crop, Full Image, Rotate Left and Right, filters each with a small preview thumbnail, Brightness and Contrast sliders with visible values and a reset, Reset in the top bar, and bottom actions Apply to This Page, Apply to All Pages and Save Changes.
- Non-destructive: the edit changes PageEdit only; the original file is never modified. Preview uses the proxy; final render uses the original at export time.
- Apply to All Pages applies filter, brightness, contrast and rotation (not corners) to every page. Say so in the UI copy only if the Stitch screen has room for it; otherwise log it.
- Corner constraints: keep a valid convex quadrilateral inside the image; handle very small crops.
- Tests: corner math, edit pipeline determinism, filter application, reset behavior, apply-to-all, widget tests in light, dark and 200% text.

## Task 9: Screen 4, Save and Export
Editable file name (default "Scan YYYY-MM-DD" using the current date, sanitized for illegal characters, length-limited, uniqueness handled), two selectable format cards (PDF with the description "Combine all pages into one document."; Image with JPG or PNG and the description "Save pages as separate images."), Quality (Small, Balanced, High), PDF Page Size (Auto, A4, Letter) in a compact expandable section shown only for PDF, an export summary (name, number of pages, format, quality, estimated size), and a large "Save Document" button.
- Estimated size: compute from encoding the first page at the chosen quality and multiplying, shown as "about X MB"; show nothing if it cannot be estimated.
- Export engine: render each page from the ORIGINAL with its PageEdit, one page at a time in an isolate, with real progress (page n of N) and cancel. PDF pages never stretch images: Auto uses the image's aspect ratio; A4 and Letter fit the image inside the page keeping aspect ratio, centered with a small margin.
- Save location: reuse the app's existing download/save mechanism (Android scoped storage approach already chosen, iOS Documents and share sheet). For several images, save them together with numbered names (name_1.jpg, ...) using the same mechanism; extend it for multiple files if needed.
- Failure handling: storage unavailable or full, write failure, cancelled export, out of memory. Each with a friendly message and a recovery action (Retry, Change location is NOT added unless the app already has it, Reduce quality). Do not delete the session on failure.
- Tests: file name sanitizing, page size math, quality mapping, estimated size, PDF output opens and has the right page count and sizes, image export count and names, failure paths.

## Task 10: Screen 5, Export Success
Simple success icon, "Document Saved", file name, format, number of pages, saved file information (location and size), primary actions Share Document and Open Document, secondary action Scan Another Document. No celebration animation. Share uses share_plus with all files for image exports. Open uses open_filex (for several images, open the first and say so in the saved-file information). Scan Another clears the session and temp files and returns to the camera. Clean up the session temp folder after a successful save.

## Task 11: Errors, states and hardening
- Verify every required state has a designed screen or component and a friendly message with a next action, and no developer text anywhere (reference code only for unknown errors).
- Lifecycle: app backgrounded or killed mid-scan or mid-export; low memory; rotation; camera in use by another app; permission revoked while open.
- Memory test with 30 large pages (peak memory and time reported), a 50 MP photo from the gallery, a corrupt image, a 0-byte image, and an unsupported image type.
- Confirm no network request is made anywhere in the scanner flow (log or proxy check) and that it works in airplane mode.
- Accessibility pass (TalkBack labels and order, 200% text, contrast numbers, reduced motion) and a dark-mode parity check of all five screens plus states.

## Task 12: Privacy, docs and checklist (apply directly, show the diff in the work log)
- Update docs/convertly-legal-content.md AND the in-app Privacy, Terms and About pages: the scanner uses the camera and photos; scans are processed on the device, are not uploaded, and are saved only where the user saves them; the camera permission is used only for scanning. Keep placeholders as they are.
- Update docs/convertly-release-checklist.md (new camera permission and Play Data safety note, new screens, new tests, APK size), docs/convertly-ui-spec.md, docs/scanner-spike.md and docs/local-capability-matrix.md.
- Android: camera permission and feature declarations (camera not required so the app still installs on devices without one), iOS NSCameraUsageDescription and photo library strings with plain wording.

## Task 13: Final verification
- flutter analyze clean; all unit, widget and golden tests green (light and dark, 200% text); integration tests for: ICO conversion, PDF to images with a range, WebP, and a scan session flow using sample images (gallery import path) from import to saved PDF.
- Report APK/AAB size before and after, peak memory for the scanner, and timing for a 10-page export.
- Produce docs/final-report.md: summary of each task, the decision log highlights, every deviation from the Stitch designs (should be none or clearly justified), backend changes I must make (if any), and a "Verify on a real phone" checklist (live detection in low light, auto-capture, torch, permission denial, gallery import, export and share on Android 13+, low-end device).

Start with Task 1 now, and continue through Task 13 without waiting for me.