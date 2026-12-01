# Convertly v1.0.0: Complete Release Checklist

Tick every box before publishing. Anything you cannot tick is either fixed first or written down as a known limitation.

Scope of v1.0.0: **100% offline, on-device mode** (`AppConfig.serverToolsEnabled = false`). All visible conversions and Document Scanner captures run locally on the device; server-only tools, `ServerMonitor`, `INTERNET` permission, and backend/Supabase/Render flows are disabled for v1.0.0 (see `docs/server-tools-reenable.md` for future server re-enablement).

---

## 1. App basics and branding

- [ ] App name is "Convertly" everywhere (Android label, iOS display name, store listing, in-app headers)
- [ ] Logo is final and used consistently (app bar, Splash, About)
- [ ] Android adaptive icon (foreground + background + monochrome for themed icons) and legacy icon
- [ ] iOS app icon set (all sizes, no transparency)
- [ ] Native splash screen configured (logo on the correct light and dark background, no white flash in dark mode)
- [ ] Android package name and iOS bundle ID final (cannot change after publishing)
- [ ] `pubspec.yaml` version is `1.0.0+1` (version name 1.0.0, build number 1; build number increases with every upload)
- [ ] Settings and About display "Version 1.0.0", read from `package_info_plus`, not hard-coded
- [ ] Debug banner off, no "debug" or "test" text anywhere in release
- [x] Only the permissions the app needs are declared (files, photos, camera with `android.hardware.camera` `required="false"` for Document Scanner; Android `WRITE_EXTERNAL_STORAGE` has `maxSdkVersion="28"` only; no `MANAGE_EXTERNAL_STORAGE` or broad storage permissions); each has a plain explanation string (iOS) and a graceful denial path
- [ ] Orientation and tablet behavior decided and tested
- [ ] Light, Dark and System themes work and persist; no hex values in widgets; fonts bundled (Inter, JetBrains Mono for file names and sizes only)

## 2. Splash screen and background ServerMonitor (Render free tier)

- [x] Native splash, then short in-app Splash (~2.2 s) that initializes local state only (never waits for network or shows server status)
- [x] `ServerMonitor` (`ServerStatusNotifier`) runs in the background, calling `GET /health` with exponential backoff + jitter and 10 s per-request timeout (~90 s cold-start budget)
- [x] `/health` is instant and makes no database or Supabase calls (set as Render's health check path)
- [x] States work: `offline`, `checking`, `waking`, `ready`, `unreachable` — feeding `ToolAvailability` only
- [x] On `ready`: `/formats` is refreshed and cached; server-only tools unlock live without restart or pull-to-refresh
- [x] Foreground low-frequency re-check runs while `ready`; pauses in background, resumes on foreground, and re-runs on connectivity change
- [x] Screen reader announces `"Server tools are available"` once when transitioning from offline/unreachable to ready
- [x] Processing screen reuses the wake-up wait for server-only jobs if the server sleeps mid-session
- [ ] Tested after a real 20-minute idle on Render (true cold start)

## 3. All tools exist and are wired to the backend

For every row: it appears in the app only if `/formats` (or the operations list) returns it, it was tested with a real file against the deployed backend, and the output opens correctly.

### 3.1 Pair conversions

| Group | Conversions | In /formats | Tested E2E | Output verified | Shown in app |
|---|---|---|---|---|---|
| Images | PNG<>JPG, JPG>WEBP, PNG>WEBP, WEBP>PNG, GIF>PNG, TIFF, BMP, ICO, AVIF, HEIC>JPG, SVG>PNG | [ ] | [ ] | [ ] | [ ] |
| Office to PDF | DOC/DOCX, XLS/XLSX, PPT/PPTX, ODT/ODS/ODP to PDF | [ ] | [ ] | [ ] | [ ] |
| Office old to new | DOC>DOCX, XLS>XLSX, PPT>PPTX | [ ] | [ ] | [ ] | [ ] |
| Spreadsheet data | XLSX>CSV, CSV>XLSX | [ ] | [ ] | [ ] | [ ] |
| Word to other | DOCX>ODT, RTF, TXT, HTML | [ ] | [ ] | [ ] | [ ] |
| Best-effort | PDF>DOCX, PPTX>DOCX (warning shown) | [ ] | [ ] | [ ] | [ ] |
| PDF extract | PDF>TXT | [ ] | [ ] | [ ] | [ ] |
| Data | JSON<>CSV, XML<>JSON, YAML<>JSON | [ ] | [ ] | [ ] | [ ] |
| Text and documents | TXT>DOCX, MD>HTML, MD>DOCX, RTF>DOCX, HTML>PDF, EPUB>PDF | [ ] | [ ] | [ ] | [ ] |

### 3.2 Operations (multi-file or options)

| Tool | Input | Options | Output | Backend ready | App wired | Tested E2E |
|---|---|---|---|---|---|---|
| Merge PDF | 2+ PDFs, ordered | none | 1 PDF | [ ] | [ ] | [ ] |
| Split PDF | 1 PDF | page ranges / every N | many files or ZIP | [ ] | [ ] | [ ] |
| Extract pages | 1 PDF | page ranges | 1 PDF | [ ] | [ ] | [ ] |
| Rotate PDF | 1 PDF | 90/180/270, scope | 1 PDF | [ ] | [ ] | [ ] |
| Compress PDF | 1 PDF | level (if exposed) | 1 PDF, before/after size | [ ] | [ ] | [ ] |
| Images to PDF | 1+ images, ordered, mixed types | page order | 1 PDF | [ ] | [ ] | [ ] |
| PDF to JPG/PNG | 1 PDF | DPI/quality | many files or ZIP | [ ] | [ ] | [ ] |
| Protect PDF | 1 PDF | password | 1 PDF | [ ] | [ ] | [ ] |
| Unlock PDF | 1 PDF | password | 1 PDF | [ ] | [ ] | [ ] |
| Image options | 1 image | quality, resize, rotate, strip metadata | 1 image | [ ] | [ ] | [ ] |

### 3.3 Rules

- [x] Nothing unsupported is ever shown (no "Coming soon", no dead chips, no examples that neither engine supports)
- [x] `docs/local-capability-matrix.md` is current with Class A (local), Class B (server-only), and Class C (local with caveat) classifications
- [x] Class A tools always route to `LocalEngine` even when online (never uploaded)
- [x] Class B tools stay visible but locked (blurred + `"Needs internet"`) while offline, and unlock live when the server is ready
- [x] First-launch offline startup uses `BundledFormatsSnapshot` and refreshes when `/formats` loads
- [x] Popular Conversions, Quick Tools, example chips and category lists are generated from cached/live `/formats` plus `LocalCapabilitiesCatalog`
- [x] Tapping any available tool opens Setup (or the multi-file screen) with the source and target preselected; tapping a locked tool opens the `"Needs internet"` explanation sheet
- [x] Best-effort chip and warnings appear when the backend or local engine emits them

## 4. Screens

- [ ] 00 Splash
- [ ] 01 Home (upload section, Quick Tools, Supported Formats from backend, max file size from backend or `AppLimits`)
- [ ] 02 Conversion Setup (file card, output buttons only, Convert button text, security note)
- [ ] 03 Processing (real upload progress, queued, processing, tracker, info note)
- [ ] 04 Result (download, share, expiry countdown, Convert another file)
- [ ] 05 Tools (search, popular, 5 categories)
- [ ] 06 Settings (appearance, language, haptics, max file size, supported formats, Privacy, Terms, About, version)
- [ ] 07 Category Detail (one reusable screen, search, popular, tool list)
- [x] Document Scanner screens (Camera, Review, Crop & Edit, Save & Export, Export Success) and tests (offline-only, no network calls)
- [ ] Bottom navigation keeps state; back button behaves correctly on every screen
- [ ] Each screen has loading (skeleton), empty, error, offline and cold-start states

## 5. Error handling

### 5.1 What users see (friendly, with a next action)

| Situation | Message (plain language) | Action |
|---|---|---|
| Server waking | "Waking up the server. This can take up to a minute." | Wait, auto-retry |
| Server unreachable | "We couldn't reach the server." | Retry |
| No internet | "You're offline." | Auto-resume, Continue offline if cached |
| 429 or 503 | "The server is busy. Retrying in N s." | Live countdown, Retry now, Cancel |
| File too large | "PPTX files must be under 15 MB. Yours is 22.4 MB." | Choose another file |
| Unsupported format | "We can't convert this file type yet." | Show closest supported formats |
| Extension and content mismatch | "This file is named .jpg but looks like a PNG." | One-tap fix |
| Empty or 0-byte file | "This file is empty." | Choose another file |
| Corrupt file | "We couldn't read this file. It may be damaged." | Choose another file |
| Password required or wrong | "This PDF needs a password." / "That password isn't correct." | Re-enter password |
| Invalid page range | "Enter pages like 1-3, 5, 8-10." | Fix inline |
| Too many files or total size | "You can merge up to N files (M MB total)." | Remove files |
| Upload failed or network drop | "The upload was interrupted." | Retry |
| Conversion failed | Backend's friendly message | Retry, Choose another format |
| Timeout or out of memory | "This file is too complex to convert right now." | Try a smaller file |
| Job interrupted by server restart | "The server restarted. Please try again." | Retry |
| Job or link expired | "Files are deleted 24 hours after upload." | Convert again |
| Download failed | "The download didn't finish." | Retry |
| Storage or permission denied | Explanation of why access is needed | Open settings |
| Local out of memory | "This file is too large for your device's memory." | Close other apps or try a smaller file |
| Local unreadable file | "We couldn't read this file." | Check that the file isn't damaged and try again |
| Unsupported PDF feature | "This PDF uses a feature that isn't supported offline." | Try another PDF file |
| PDF password missing/wrong | "The PDF password is missing or incorrect." | Enter the correct password and try again |
| Unknown error | "Something went wrong." plus a short reference code | Retry, Copy reference code |

### 5.2 Developer errors must never reach the user

- [ ] No stack traces, exception class names, raw JSON, URLs, SQL, file system paths or HTTP status text on any screen
- [ ] `ErrorWidget.builder` replaced in release with a friendly fallback screen (no red or yellow error screens)
- [ ] Global handlers installed: `FlutterError.onError`, `PlatformDispatcher.instance.onError`, and a guarded zone; errors are logged (debug only) and mapped to the friendly taxonomy
- [ ] Debug logging is disabled in release (`kReleaseMode`); no `print` of file names, URLs or tokens
- [ ] Contract mismatches (unexpected backend response) show the generic "Something went wrong" message and a reference code, with details only in debug logs
- [ ] The only technical text a user may see is a short reference code, from the request ID, on unknown errors
- [ ] Backend errors map by `code`, not by parsing message text; unknown codes fall back to a safe generic message
- [ ] Backend never returns stack traces or internal paths (check the deployed API with bad input)

### 5.3 Behavior

- [ ] No infinite spinners: every wait has a timeout and a "taking longer than usual" message
- [ ] Double-tap on Convert, Retry or Download cannot start two jobs
- [ ] Cancel stops the upload and polling; back button asks for confirmation mid-conversion
- [ ] App backgrounded or killed mid-job: the job id is persisted and the app resumes or explains
- [ ] Toasts or snackbars only for short confirmations; lasting problems use inline messages

## 6. Backend and deployment

- [ ] Render service deployed from Docker, single worker, health check path `/health`, region chosen
- [ ] Environment variables set (Supabase URL and service role key, CORS origins, limits, LibreOffice flag, salts, cleanup token)
- [x] Production API is HTTPS only; app release build uses the Render HTTPS URL via `--dart-define=API_BASE_URL` (with production HTTPS default in `kReleaseMode` and cleartext blocked in release `network_security_config.xml`)
- [x] No cleartext traffic in release (Android `network_security_config.xml` forbids cleartext; debug localhost moved to `src/debug/`); ATS satisfied (iOS, `ITSAppUsesNonExemptEncryption = false`, `PrivacyInfo.xcprivacy` added — Xcode build unverified on Windows)
- [ ] Supabase: `uploads` and `results` buckets are private, migrations applied, bucket CORS allows signed uploads
- [ ] Service role key exists only on Render, never in the app, repo or chat
- [ ] 24-hour cleanup runs on a schedule (Supabase pg_cron or an external scheduler) and deletes inputs, outputs, ZIPs and orphans
- [ ] A scheduled job keeps Supabase from pausing; keep-alive choice for Render decided and documented
- [ ] Rate limiting, file-size limits, file-count limits and admission control (503 with Retry-After) active
- [ ] Memory checked on Render with the largest allowed file of each type; limits set about 20% below the crash point
- [ ] Hostile files tested: huge image, 200-slide PPTX, corrupt PDF, encrypted PDF, zip bomb
- [ ] Passwords for Protect and Unlock never stored or logged (verified in logs and database)
- [ ] Backend logs contain no file contents and no raw IP addresses

## 7. Security and privacy

- [ ] No secrets in the app bundle; no analytics or advertising SDKs (or they are declared in the policy and store forms)
- [ ] Signed URLs are short-lived; the app never logs them
- [x] Downloaded and locally converted files go to the user-visible `Convertly` folder (`Download/Convertly` via MediaStore on Android 10+ without storage permission, `Download/Convertly` with `WRITE_EXTERNAL_STORAGE` `maxSdkVersion="28"` on Android 9 and older, and `Documents/Convertly` with `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` on iOS + share sheet)
- [ ] Password fields are obscured, not persisted, and cleared after use
- [ ] Privacy, Terms and About pages contain the final text (see `convertly-legal-content.md`), with placeholders replaced
- [ ] The privacy policy matches what the app and backend really do (re-read it against the code)
- [ ] A public URL for the privacy policy exists (required by Google Play and recommended for the App Store)

## 8. Accessibility and responsiveness

- [ ] 48 dp touch targets; text scales to 200% without clipping
- [ ] Screen reader labels on all icons and buttons; reorder works without dragging
- [ ] Status changes and errors are announced
- [ ] Contrast checked in both themes (AA)
- [ ] Reduced motion respected
- [ ] Tested at 360 dp, 411 dp, small phone with large text, and a tablet; safe areas and keyboard insets correct

## 9. Quality gates

- [x] `flutter analyze` has no issues (0 issues)
- [x] Unit, widget and golden tests pass (light and dark, 180/180 tests)
- [ ] Integration tests pass against the real backend (PNG to JPG, DOCX to PDF, merge, split, rotate, compress, images to PDF)
- [ ] Backend pytest suite passes, including OOM, timeout and restart-mid-job tests
- [ ] Manual QA on at least one low-end Android phone, one recent Android (13+), and an iPhone if shipping to iOS
- [ ] Tested on mobile data and Wi-Fi, airplane mode mid-upload, backend down, 503 with Retry-After, cold start
- [ ] Release build (not debug) tested end to end; R8 or minification does not break JSON parsing

## 10. Store release

- [ ] Release signing key created and backed up safely (losing it blocks updates)
- [x] Android App Bundle built (`app-release.aab`, R8 enabled, `targetSdkVersion` 36, `allowBackup="false"`); version 1.0.0 (1) *(requires real `key.properties` keystore before Play upload)*
- [ ] Store listing: name, short and full description, screenshots (light and dark if you want), feature graphic, category (Tools or Productivity)
- [ ] Google Play Data safety form completed to match the privacy policy (files uploaded temporarily, not sold, not shared for ads)
- [ ] Content rating questionnaire done; target audience set
- [ ] Privacy policy URL added in the console
- [ ] Support email and, if available, a website added
- [ ] Internal or closed testing track used before production
- [ ] Apple: bundle ID, privacy nutrition label, review notes, test instructions (only if releasing on iOS)

## 11. After launch

- [ ] Watch Render memory, restarts and error logs for the first week
- [ ] Check that cleanup deletes files on schedule
- [ ] Collect failed-conversion reports and update the capability matrix
- [ ] Plan v1.1: direct (no storage) mode, best-effort flags, per-type limits from `/formats`

## 12. Document Scanner Rework Notes

- **Dependencies:** `opencv_dart: ^2.2.2` (`dartcv4: ^2.2.2`, Apache-2.0) for captured-photo edge detection (`+10.9 MB` on `arm64-v8a` release APK: `44.2 MB` -> `55.1 MB`).
- **Navigation & Privacy:** 4-tab bottom navigation (`Home`, `Tools`, `Scan`, `Settings`) opening `ScannerHomeScreen`. Recent scans list (names, counts, sizes, timestamps, and cached first-page thumbnails) is stored strictly on-device in local JSON, never uploaded, and cleared on uninstall.
- **On-device verification still required on physical Android/iOS:** camera flash auto/on/off in low light, OpenCV edge detection on real angled documents, gallery multi-import, and `Download/Convertly` open/share on Android 13+.
