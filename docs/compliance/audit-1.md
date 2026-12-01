# Convertly App Store Compliance Audit — Round 1 (`audit-1`)

**Date:** 2026-12-01  
**Skill:** `app-store-compliance` (rule pack `v2.5.6`) + Convertly-specific checks (A–F)  
**Scope:** `mobile/lib`, `mobile/android`, `mobile/ios`, `mobile/pubspec.yaml`, `mobile/pubspec.lock`, merged release `AndroidManifest.xml`, `docs/convertly-legal-content.md`, `docs/convertly-release-checklist.md`.

---

## 1. Findings Table

| ID | Area | Store | Finding | Evidence (File & Line) | Severity | Decision |
|---|---|---|---|---|---|---|
| `C-01` | Privacy Manifest | Apple | `PrivacyInfo.xcprivacy` is missing from `mobile/ios/Runner/` while Flutter & plugins (`shared_preferences`, `camera`, `image_picker`, `file_picker`, `path_provider`) access Required Reason APIs (`UserDefaults`, `FileTimestamp`, `DiskSpace`). | `mobile/ios/Runner/` (no `PrivacyInfo.xcprivacy`); guard `FLUTTER-PRIVACY-MANIFEST-MISSING` | **Blocker** | **FIX** |
| `C-02` | Permissions (Merged Manifest) | Google | Plugins merge unused `RECORD_AUDIO`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, and `READ_EXTERNAL_STORAGE` into the release manifest. `READ_MEDIA_*` without a core-gallery declaration violates Google Play's Photo & Video permissions policy. | `mobile/build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml:59-65` | **Blocker** | **FIX** |
| `C-03` | Network / Cleartext | Both | `AppConfig.apiBaseUrl` defaults to cleartext `http://10.0.2.2:8000` / `http://localhost:8000` even in `kReleaseMode` if `--dart-define=API_BASE_URL` is omitted; `network_security_config.xml` also allows cleartext localhost in release builds. | `mobile/lib/core/config/app_config.dart:12-20`; `mobile/android/app/src/main/res/xml/network_security_config.xml:5-9` | **High** | **FIX** |
| `C-04` | Release Optimization (R8) | Google | `release` buildType in `build.gradle.kts` does not explicitly set `isMinifyEnabled = true` and `isShrinkResources = true`. | `mobile/android/app/build.gradle.kts:33-42`; guard `ANDROID-R8-OPTIMIZATION-MISSING` | **High** | **FIX** |
| `C-05` | Export Compliance | Apple | `ITSAppUsesNonExemptEncryption` is not set in `Info.plist`, which stalls App Store Connect builds in "Missing Compliance". | `mobile/ios/Runner/Info.plist`; guard `APPLE-EXPORT-COMPLIANCE-MISSING` | **High** | **FIX** |
| `C-06` | Hardware Feature Flag | Google | `camera_android_camerax` merges `<uses-feature android:name="android.hardware.camera.any" />` without `android:required="false"`, which can exclude devices without a camera on Google Play. | `mobile/build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml:57` | **Medium** | **FIX** |
| `C-07` | Backup Exclusion | Google | `android:allowBackup` is not explicitly set on `<application>`, defaulting to `true` and allowing ADB/cloud backup of local scan records and thumbnails. | `mobile/android/app/src/main/AndroidManifest.xml:16-20` | **Medium** | **FIX** |
| `C-08` | Release Signing | Google | `build.gradle.kts` hardcodes `signingConfig = signingConfigs.getByName("debug")` for `release` instead of reading `android/key.properties` when available (with debug fallback only for local unconfigured builds). | `mobile/android/app/build.gradle.kts:34-37` | **High** | **FIX** (wiring) / **NEEDS MY INPUT** (keystore) |
| `C-09` | Privacy Policy URL & Legal Placeholders | Both | In-app Privacy Policy, Terms, and About exist, but `[DEVELOPER NAME]`, `[SUPPORT EMAIL]`, `[EFFECTIVE DATE]`, `[GOVERNING LAW]`, `[WEBSITE URL]` are placeholders and no public Privacy Policy URL is hosted yet. | `mobile/lib/core/constants/legal_content.dart:14-18`; `docs/convertly-legal-content.md:7-13`; guard `APPLE-5.1.1-MISSING-PRIVACY-POLICY`, `GOOGLE-MISSING-PRIVACY-POLICY` | **Blocker** | **NEEDS MY INPUT** |
| `C-10` | Store Forms & Questionnaires | Both | Google Play Data Safety, Apple App Privacy Nutrition Labels, IARC Content Rating, Apple 2026 Age Rating, and closed testing (12 testers / 14 days for new personal Play accounts) require console submission and developer confirmation. | Guard `APPLE-PRIVACY-NUTRITION-LABELS`, `APPLE-2.3-AGE-RATING-2026`, `GOOGLE-12-TESTER-RULE` | **High** | **NEEDS MY INPUT** |
| `C-11` | Backend Readiness & Trademark | Both | Render free-tier backend must be awake/verified before review; `"Convertly"` trademark clearance should be checked by the developer. | `render.yaml`; `docs/convertly-release-checklist.md:34,146` | **Medium** | **NEEDS MY INPUT** |
| `C-12` | Account Deletion (False Positive) | Apple | Guard flagged `APPLE-5.1.1-NO-ACCOUNT-DELETION` on `signUpload(...)`. | `mobile/lib/core/services/remote_engine.dart:286` | **Blocker** (guard) | **WON'T FIX** — Convertly has no user accounts, login, or registration; `signUpload` requests a signed storage upload URL. |
| `C-13` | Runtime Permissions (False Positive) | Google | Guard flagged `ANDROID-RUNTIME-PERMISSIONS` on `MainActivity.kt:107`. | `mobile/android/app/src/main/kotlin/com/convertly/convertly_mobile/MainActivity.kt:104-145` | **High** (guard) | **WON'T FIX** — `WRITE_EXTERNAL_STORAGE` is already checked dynamically at runtime only on API <= 28 (`maxSdkVersion="28"`) and maps denial to `StoragePermissionDeniedError`. |

---

## 2. Convertly-Specific Checks (A–F)

### A. Permissions and Data Access
- **Android declared (`mobile/android/app/src/main/AndroidManifest.xml`):** `INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA` (with `android.hardware.camera` `required="false"`), `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`). No `MANAGE_EXTERNAL_STORAGE`.
- **Android merged from plugins (`merged_manifest/release`):** `RECORD_AUDIO` (from `camera_android_camerax`), `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`), `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, and `android.hardware.camera.any` (without `required="false"`). **Action:** Remove unused permissions with `tools:node="remove"` and set `android.hardware.camera.any` `required="false"` (`C-02`, `C-06`).
- **iOS (`mobile/ios/Runner/Info.plist`):** `NSCameraUsageDescription` ("Convertly uses your camera only to scan documents on your device.") and `NSPhotoLibraryUsageDescription` ("Select photos from your library to convert or scan them on your device.") are specific and truthful. No unused usage strings.
- **Runtime permission flows:** Camera permission denial shows a clear explanation and an "Open Settings" button (`scanner_camera_screen.dart:412,802`), while the rest of the app (Home, Tools, file/photo picker) remains fully usable. Android <= 28 storage denial maps to `StoragePermissionDeniedError` (`file_saver_io.dart:214`).

### B. Privacy and Data Handling
- **Verified data flows:**
  - **Local conversions (Class A) & Document Scanner:** Processed 100% on-device; zero network calls. Recent scans list (names, page counts, sizes, timestamps, first-page thumbnails) is stored locally in JSON (`ScanRecordStore`), never uploaded, and deleted on removal or uninstall.
  - **Server-only conversions (Class B):** Files, file names, sizes, formats, and job metadata are uploaded over HTTPS to the backend (`supabase` private buckets + Render FastAPI) and deleted automatically ~24 hours after upload.
  - **Protect/Unlock PDF:** Password is sent over HTTPS in-memory for the job and cleared from controller/engine state (`conversion_controller.dart:246`, `remote_engine.dart:730`); not persisted or logged.
  - **Rate limiting:** Backend uses a salted one-way hash of the IP address (`IP_HASH_SALT` in `render.yaml`).
  - **Third-party SDKs (`pubspec.lock`):** Zero analytics, advertising, tracking, or crash-reporting SDKs (`firebase`, `sentry`, `crashlytics`, `admob`, `mixpanel`, `amplitude` all absent).
- **Legal content match:** `docs/convertly-legal-content.md` and `mobile/lib/core/constants/legal_content.dart` match the verified behavior (including `Convertly` folder save locations, 24-hour deletion, 50 MB / 15 MB limits matching `AppLimits`, and local recent scans). Placeholders remain intentionally for developer input.
- **Logging:** `main.dart` (`FlutterError.onError`, `PlatformDispatcher.instance.onError`, `runZonedGuarded`), `api_client.dart:129`, and `dto_parser.dart:93` all guard `developer.log` with `!kReleaseMode`. No passwords, signed URLs, or file names are logged in release.
- **Store answers:** Prepared in `docs/compliance/data-safety-answers.md`.

### C. Account and User Content Rules
- Convertly has **no user accounts, no login, no registration, no user-generated content sharing, no ads, no in-app purchases, no subscriptions, and no external payment links**. Account deletion rules (Apple 5.1.1(v) and Google Play account deletion) do **not** apply.

### D. Store Listing Truthfulness and Branding
- In-app copy does not claim "100% offline", "supports all formats", or "AI", and marks approximate conversions (`PDF > DOCX`, `PPTX > DOCX`) as best-effort.
- Truthful store listing copy drafted in `docs/compliance/store-listing.md` (clearly separating offline vs. server-only conversions and avoiding Microsoft/Adobe/Google/Apple trademarks and logos).
- Trademark clearance for `"Convertly"` is flagged under **Needs My Input**.

### E. Functionality, Stability, and Review Readiness
- **Placeholders / Debug UI:** Zero "Coming soon", lorem ipsum, or debug banners in release (`MaterialApp` has `debugShowCheckedModeBanner: false` or default; `ErrorWidget.builder` replaced in `kReleaseMode` with `_ReleaseErrorFallback` in `main.dart:42-44`).
- **HTTPS & Error Handling:** Fixed via `C-03` (`AppConfig` + release `network_security_config.xml`). Offline/unreachable/error states map to friendly `AppError` messages with next actions.
- **Review notes:** Written in `docs/compliance/review-notes.md` (covering offline features, server-only features, and Render cold-start delay).

### F. Technical Store Requirements
- **Android:** `minSdkVersion="24"`, `targetSdkVersion="36"` (meets the 31 August 2026 API 36 requirement), `versionCode="1"`, `versionName="1.0.0"`, `applicationId="com.convertly.convertly_mobile"`, adaptive icon with monochrome (`ic_launcher.xml`), `FileProvider` with `exported="false"` and `grantUriPermissions="true"`, `MainActivity` `exported="true"` (launcher only). R8 (`C-04`), `allowBackup="false"` (`C-07`), and `key.properties` signing (`C-08`) are in the fix list.
- **iOS:** `PRODUCT_BUNDLE_IDENTIFIER = com.convertly.convertlyMobile`, `IPHONEOS_DEPLOYMENT_TARGET = 13.0`, `CFBundleDisplayName = Convertly`, `UIFileSharingEnabled = true`, `LSSupportsOpeningDocumentsInPlace = true`, `AppIcon.appiconset` present, `LaunchScreen.storyboard` present. `PrivacyInfo.xcprivacy` (`C-01`) and `ITSAppUsesNonExemptEncryption` (`C-05`) are in the fix list. All iOS runtime/Xcode checks are **unverified on iOS** (Windows environment).
- **Dependencies:** All direct dependencies use permissive licenses (MIT, BSD-3-Clause, Apache-2.0 — including `opencv_dart: ^2.2.2` Apache-2.0 and `flutter_image_compress: ^2.5.1` MIT). No AGPL/GPL/Syncfusion packages. `flutter pub outdated` showed 14 direct dependencies with newer major/minor versions available, none blocking.
- **Content/Age Rating & Accessibility:** Suggested answers written in `docs/compliance/rating-answers.md`. Accessibility basics (48 dp targets, `Semantics` labels, 200% text scaling) are covered in existing widget tests.
