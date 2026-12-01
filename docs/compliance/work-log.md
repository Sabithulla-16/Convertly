# Convertly App Store Compliance Work Log

## Step 0: Load Skill, Context, and Policies (2026-12-01)

- **Skill used:** `app-store-compliance` (paired with `app-store-audit`) from `C:\Users\sabit\.gemini\config\plugins\app-store-compliance\`, rule pack **v2.5.6** (117 dated sources verified between `2026-07-13` and `2026-11-30`).
- **Coverage:** Both **Apple App Store** (App Review Guidelines, Privacy Manifests, App Privacy Nutrition Labels, 2026 Age Rating, EU/Global regulatory rules) and **Google Play** (Developer Program Policies, Data Safety, target API level, Photo/Video permissions, R8, 12-tester closed test).
- **Context files read:**
  - `docs/agent-brief.md` (design preservation rules, Task 0 FileSaver & Document Scanner brief)
  - `docs/convertly-ui-spec.md`
  - `docs/convertly-release-checklist.md`
  - `docs/convertly-legal-content.md`
  - `docs/decision-log.md`
  - `docs/work-log.md`
- **Live policy verification (2026-12-01):**
  - **Google Play Target API Level (verified via `support.google.com`):** Since **31 August 2026**, new apps and app updates must target **Android 16 (API level 36)** or higher (extension window ended 1 November 2026). Convertly's merged manifest already resolves `targetSdkVersion="36"`.
  - **Google Play Photo & Video Permissions:** Broad `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` permissions are restricted to core-gallery apps since 28 May 2025; utility apps must use the Android Photo Picker / SAF.
  - **Apple Privacy Manifest & Required Reason APIs (verified via `developer.apple.com`):** `PrivacyInfo.xcprivacy` is mandatory since 1 May 2024 for apps and third-party SDKs calling Required Reason APIs (`UserDefaults`, `FileTimestamp`, `DiskSpace`, etc.).
  - **Unverified on Windows:** iOS Xcode build, archive Privacy Report, and iOS simulator/device verification cannot be run on Windows and are marked **unverified on iOS / verify before submission**.

---

## Step 1: Initial Compliance Audit (`audit-1`) (2026-12-01)

- Ran `app-store-compliance-guard.sh` (v2.5.6) via Git Bash against `mobile/`:
  - Guard reported: `critical=2`, `high=6`, `medium=2` (`BLOCKED`).
- Audited `mobile/lib`, `mobile/android`, `mobile/ios`, `mobile/pubspec.yaml`, `mobile/pubspec.lock`, merged release `AndroidManifest.xml`, Gradle/Xcode configs, and `docs/convertly-legal-content.md`.
- **Key findings triaged:**
  - **FIX (Blocker/High):**
    1. `FLUTTER-PRIVACY-MANIFEST-MISSING`: No `PrivacyInfo.xcprivacy` in `mobile/ios/Runner/`.
    2. Merged `AndroidManifest.xml` pulls in unused `RECORD_AUDIO`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE`, and unflagged `android.hardware.camera.any` from plugins (`camera_android_camerax`, `open_filex`, `file_picker`).
    3. `AppConfig.apiBaseUrl` falls back to cleartext `http://10.0.2.2:8000` / `http://localhost:8000` even in `kReleaseMode` if `--dart-define=API_BASE_URL` is omitted, and `network_security_config.xml` allows cleartext to localhost in release.
    4. `ANDROID-R8-OPTIMIZATION-MISSING`: `release` buildType in `mobile/android/app/build.gradle.kts` does not explicitly set `isMinifyEnabled = true` and `isShrinkResources = true`.
    5. `ITSAppUsesNonExemptEncryption` missing in `mobile/ios/Runner/Info.plist`.
    6. `android:allowBackup` not explicitly set to `false` in `AndroidManifest.xml`.
    7. `release` signing in `mobile/android/app/build.gradle.kts` uses `debug` keys directly instead of loading `android/key.properties` when present.
  - **WON'T FIX (False positives):**
    - `APPLE-5.1.1-NO-ACCOUNT-DELETION` (`remote_engine.dart:286`): Triggered by `signUpload`; Convertly has no user accounts or login.
    - `ANDROID-RUNTIME-PERMISSIONS` (`MainActivity.kt:107`): Already checks `WRITE_EXTERNAL_STORAGE` dynamically at runtime only on API <= 28 (`maxSdkVersion="28"`) and maps denial to `StoragePermissionDeniedError`.
  - **NEEDS MY INPUT:**
    - Public Privacy Policy URL, `[DEVELOPER NAME]`, `[SUPPORT EMAIL]`, `[EFFECTIVE DATE]`, `[GOVERNING LAW]`, `[WEBSITE URL]`, release keystore (`android/key.properties`), Play Console / App Store Connect questionnaires & assets, backend warm-up before review, and trademark check on `"Convertly"`.
- Wrote `docs/compliance/audit-1.md`, `docs/compliance/data-safety-answers.md`, `docs/compliance/store-listing.md`, `docs/compliance/review-notes.md`, and `docs/compliance/rating-answers.md`.

---

## Step 2: Fix Loop & Verification (2026-12-01)

Committed pre-audit work (`02e4342`) and created branch `compliance-fixes`. Applied 4 logical fix commits:
1. `dfd53e3` — `fix(ios): add PrivacyInfo.xcprivacy and ITSAppUsesNonExemptEncryption` (`C-01`, `C-05`).
2. `b8f42f1` — `fix(android): strip unused plugin permissions, set camera.any optional, disable allowBackup` (`C-02`, `C-06`, `C-07`).
3. `93139d4` — `fix(network): enforce HTTPS-only in release builds and move localhost cleartext to debug` (`C-03` + unit tests in `mobile/test/core/config/app_config_test.dart`).
4. `1854b43` — `fix(android): enable R8 minification/shrinking and key.properties release signing` (`C-04`, `C-08` + `mobile/android/key.properties.example`).

### Verification Gates
- `dart format lib/core/config/app_config.dart test/core/config/app_config_test.dart` — clean (0 changed)
- `flutter analyze` — `No issues found!`
- `flutter test` — `180 / 180` tests passed
- `flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com` — built `app-release.apk` (`128.8MB`)
- `flutter build appbundle --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com` — built `app-release.aab` (`100.8MB`)
- Verified merged release `AndroidManifest.xml` contains zero `RECORD_AUDIO`, `READ_MEDIA_*`, or `READ_EXTERNAL_STORAGE` permissions, `targetSdkVersion="36"`, `allowBackup="false"`, and `android.hardware.camera.any` `required="false"`.
- Re-ran `app-store-compliance-guard.sh` -> `docs/compliance/audit-2.md`: 0 code-fixable blockers or highs remain.

---

## Step 3: Final Report & Documentation Updates (2026-12-01)

- Wrote `docs/compliance/final-report.md`.
- Updated `docs/convertly-release-checklist.md` for verified items (`network_security_config.xml` / HTTPS-only, `PrivacyInfo.xcprivacy` + `ITSAppUsesNonExemptEncryption`, `flutter analyze`, `flutter test`, `app-release.aab` with R8).
- `docs/convertly-legal-content.md` required **no changes** (verified against code: 50 MB / 15 MB limits, 24h auto-deletion, on-device Document Scanner & recent scans, `Convertly` folder paths, and zero analytics/ads SDKs all match; placeholders preserved for developer input).
