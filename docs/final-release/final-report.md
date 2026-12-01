# Convertly v1.0.0 Final Release Report

**Date:** 2026-12-01  
**Branch:** `final-release`  
**Build Mode:** Offline / Local-Only (`AppConfig.serverToolsEnabled = false`)

---

## 1. Verdict: **GO WITH CONDITIONS**

Convertly's codebase, tests (`185/185` passing), static analysis (`0` issues), merged release manifest (zero `INTERNET` / `ACCESS_NETWORK_STATE` / `READ_MEDIA_*` permissions, `targetSdkVersion="36"`, `allowBackup="false"`), and release builds (`app-release.aab` at `82.2 MB`, split-per-ABI APKs at `30.1–43.1 MB`) are **code-ready for v1.0.0**.

It is **GO WITH CONDITIONS** (not an unconditional GO) because:
1. **Android upload signing:** `mobile/android/key.properties` is not present on disk, so the current `app-release.aab` / APKs are signed with the debug fallback key and **are not signed for Google Play upload** until you generate your upload keystore and `key.properties`.
2. **Public Privacy Policy URL:** `docs/privacy-policy/index.html` must be hosted on a public `https://` URL before submitting to Play Console or App Store Connect.
3. **Physical-device QA & iOS build:** Physical Android smoke testing (`docs/final-release/smoke-test.md`) and macOS Xcode archive/iOS device testing (unverified on Windows) remain to be run by you.

---

## 2. Audit Summary Per Area

| Area | Status | Found | Fixed | Won't Fix | Needs My Input |
|---|---|---:|---:|---:|---:|
| **A. Build & Release** | Pass with conditions | 4 | 1 (`F-01`) | 1 (`F-06`) | 2 (`F-03` keystore, `F-04` iOS Xcode) |
| **B. Tool Correctness** | Pass | 1 | 1 (`F-02`) | 0 | 0 |
| **C. Stability & Resource Safety** | Pass | 0 | 0 | 0 | 0 |
| **D. Performance** | Pass *(runtime unmeasured)* | 0 | 0 | 0 | 0 |
| **E. Security & Privacy** | Pass | 0 | 0 | 0 | 0 |
| **F. UX & Accessibility** | Pass | 1 | 0 | 1 (`F-05` contrast token) | 0 |
| **G. Operations & Decisions** | Pass | 1 | 1 (`F-07`) | 0 | 0 |
| **H. Tests & Quality Gates** | Pass | 0 | 0 | 0 | 0 |
| **I. Documentation** | Pass | 0 | 0 | 0 | 0 |
| **Total** | | **7** | **3** | **2** | **2** |

---

## 3. Visible vs. Hidden Tools (`AppConfig.serverToolsEnabled = false`)

### Visible Tools (100% On-Device)
* **Images:** All cross-conversions among `JPG`, `JPEG`, `PNG`, `WEBP`, `GIF`, `BMP`, `TIFF`, `ICO` (56 pairs, 30 MB limit), plus each raster image `→ PDF` (8 pairs, 30 MB/file, 80 MB total).
* **Structured Data:** All cross-conversions among `CSV`, `JSON`, `XML`, `YAML`, `YML` (20 pairs, 25 MB limit).
* **PDF Operations & Exports:**
  * `Merge PDF` (`op:merge:pdf->pdf`, 300 pages)
  * `Split PDF` (`op:split:pdf->zip`, 300 pages)
  * `Extract Pages` (`op:extract:pdf->pdf`, 300 pages)
  * `Rotate PDF` (`op:rotate:pdf->pdf`, 300 pages)
  * `Protect PDF` (`op:protect:pdf->pdf`, 300 pages)
  * `Unlock PDF` (`op:unlock:pdf->pdf`, 300 pages)
  * `PDF to JPG` (`op:images:pdf->jpg`, 50 pages)
  * `PDF to PNG` (`op:images:pdf->png`, 50 pages)
  * `PDF to TXT` (`pdf->txt`, 300 pages)
* **Text & Spreadsheets:** `XLSX → CSV` (25 MB), `CSV → XLSX` (25 MB), `MD → HTML` (15 MB), `TXT → PDF` (15 MB), `HTML → PDF` (15 MB, 100 pages).
* **Document Scanner:** Camera capture + multi-image gallery import, OpenCV edge detection, crop loupe, 10 filters, live brightness/contrast, and PDF/JPG/PNG export (up to 30 pages).

### Hidden Tools (Disabled Behind `SERVER_TOOLS=false`)
* **Office Converter category** and all Office pairs (`DOC/DOCX/PPT/PPTX/XLS/XLSX/ODT/ODS/ODP → PDF`, `DOC → DOCX`, `PPT → PPTX`, `XLS → XLSX/CSV`, `DOCX → ODT/RTF/TXT/HTML/EPUB/MD`, `PDF → DOCX`, `PPTX → DOCX`, `TXT/MD/RTF/HTML/EPUB → DOCX`).
* `SVG → PNG` and `Compress PDF` (`compress_pdf`) — hidden because neither has a local converter handler.

---

## 4. Remaining Blockers & Highs (Next Action)
* **`F-03` (Blocker for Play Upload):** Create an upload keystore and `mobile/android/key.properties` before building the final Play Store AAB:
  ```powershell
  keytool -genkey -v -keystore C:\Users\sabit\convertly-upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
  ```
  Then copy `mobile/android/key.properties.example` to `mobile/android/key.properties`, fill in `storePassword`, `keyPassword`, `keyAlias=upload`, and `storeFile=C:/Users/sabit/convertly-upload-keystore.jks`, and re-run `flutter build appbundle --release --obfuscate --split-debug-info=...`.
* **`F-04` (High for iOS):** Build and archive on macOS with Xcode 26+, verify Xcode's Privacy Report for `PrivacyInfo.xcprivacy`, and test on a physical iPhone/iPad.

---

## 5. Needs My Input
1. **Upload Keystore Creation & Backup:** Run `keytool`, configure `mobile/android/key.properties` (gitignored), and store backups safely.
2. **Host Privacy Policy Page:** Publish `docs/privacy-policy/index.html` (`docs/compliance/privacy-hosting.md`) and enter the `https://` URL in Google Play Console & App Store Connect.
3. **Store Assets & Screenshots:** Capture phone/tablet screenshots and feature graphic (1024x500).
4. **Listing Text Approval:** Review `docs/compliance/store-listing.md`.
5. **Store Forms & Age Ratings:** Confirm `docs/compliance/data-safety-answers.md` and `docs/compliance/rating-answers.md`.
6. **Developer Account Requirements (verified against current official rules):**
   * Identity verification in Play Console & App Store Connect.
   * **Google Play 12-tester rule:** New personal Play Console accounts require a closed test with at least **12 testers opted in for 14 consecutive days** before production access.
7. **Legal Review of Terms:** Have a qualified person review the Terms of Use in `docs/convertly-legal-content.md`.
8. **Trademark Check:** Run a trademark search on `"Convertly"` in your target markets.
9. **Crash Reporting Decision:** Confirm the recommended default of **none** for v1.0.0 (`docs/final-release/open-decisions.md`).

---

## 6. Cannot Be Fixed in Code
* Hosting `docs/privacy-policy/index.html` on a public HTTPS URL.
* Filling in Google Play Console (Data Safety, IARC, App Content) and App Store Connect (App Privacy, 2026 Age Rating, DSA trader status) forms.
* Developer account identity verification and the 14-day / 12-tester closed test track.
* Store listing copy/screenshot approval.

---

## 7. Only You Can Verify on a Real Phone
See `docs/final-release/smoke-test.md` for the full checklist:
* Every visible tool with a real file (and opening/sharing outputs from `Downloads/Convertly` / `Files > Convertly`).
* Document Scanner in varied lighting, Flash Auto/On/Off, open-center crop loupe, live sliders, and all 10 filters.
* Large files, low-end device memory behavior, Light/Dark mode, 200% text scaling, Airplane Mode, and permission denial/settings recovery.

---

## 8. Not Covered by Tests, Build Commands, Artifacts & Commits

### Not Covered by Tests
* Physical-device runtime frame rate, startup timing, live camera/flash hardware, and R8 release runtime behavior.
* iOS Xcode build, Privacy Report, and `Files > Convertly` behavior (Windows host).

### Exact Build Commands & Artifact Sizes
*(Note: `--no-tree-shake-icons` was **not** needed; Flutter tree-shook icon fonts automatically by ~99%.)*

```powershell
cd mobile
flutter clean
flutter pub get
flutter analyze
flutter test --reporter compact
flutter build apk --release --split-per-abi --obfuscate --split-debug-info="C:/Users/sabit/.gemini/antigravity/brain/2defe307-f21e-49bb-8ed5-c285b3846a09/scratch/symbols"
flutter build appbundle --release --obfuscate --split-debug-info="C:/Users/sabit/.gemini/antigravity/brain/2defe307-f21e-49bb-8ed5-c285b3846a09/scratch/symbols"
```

| Artifact | New Size | Previous Size |
|---|---:|---:|
| `mobile/build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` | **30.1 MB** | *(128.8 MB universal)* |
| `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` | **37.2 MB** | *(128.8 MB universal)* |
| `mobile/build/app/outputs/flutter-apk/app-x86_64-release.apk` | **43.1 MB** | *(128.8 MB universal)* |
| `mobile/build/app/outputs/bundle/release/app-release.aab` | **82.2 MB** | 100.8 MB |

* *(Artifacts above are NOT signed for Play upload because `mobile/android/key.properties` is not present.)*
* **Merged release manifest verified:** Only `CAMERA`, `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`), and `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; `INTERNET` and `ACCESS_NETWORK_STATE` absent; `targetSdkVersion="36"`, `minSdkVersion="24"`, `versionName="1.0.0"`, `allowBackup="false"`.
* **Obfuscated binary inspection (`lib/arm64-v8a/libapp.so`):** `ServerStatusNotifier`, `RemoteEngine`, and `ApiClient` symbols are absent (tree-shaken/obfuscated).

### Test Counts & Commit List (`final-release`)
* **Tests:** `180 / 180` before Part 1 -> **`185 / 185` passing** after Part 4 (`flutter analyze`: `0` issues).
* **Commits on `final-release`:**
  * `facb93c` — `feat(release): switch to local-only mode, update legal pages and store docs`
  * `d0dcf27` — `docs(release): add audit-1, audit-2, open-decisions, runbook, smoke-test, and README`
