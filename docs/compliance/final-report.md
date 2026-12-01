# Convertly App Store Compliance Final Report

**Date:** 2026-12-01  
**Branch:** `compliance-fixes`

---

## 1. Skill & Official Sources

* **Skill used:** `app-store-compliance` (with `app-store-audit`) from `C:\Users\sabit\.gemini\config\plugins\app-store-compliance\`, rule pack **v2.5.6** (117 dated sources verified between `2026-07-13` and `2026-11-30`).
* **What it covers:** Apple App Store Review Guidelines, Apple Privacy Manifests & Nutrition Labels, 2026 Age Rating, Google Play Developer Program Policies, Data Safety, Android target API level, Photo/Video permissions, R8 optimization, and EU/global regulatory rules.
* **Official sources checked live (via web search on 2026-12-01):**
  * **Google Play Target API Level (`support.google.com`):** Confirmed that since **31 August 2026**, new apps and updates must target **Android 16 (API level 36)** or higher (extension window ended 1 November 2026). Convertly's release manifest targets **API 36**.
  * **Apple Privacy Manifests (`developer.apple.com`):** Confirmed `PrivacyInfo.xcprivacy` and Required Reason API declarations are mandatory for App Store submissions since 1 May 2024.
* **Could not check / unverified:**
  * iOS Xcode build, archive Privacy Report, and physical iPhone/iPad testing (Windows environment — marked **unverified on iOS / verify before submission**).
  * Live Play Console / App Store Connect account state and Render backend runtime status.

---

## 2. Counts per Round & Final State of Blockers/Highs

| Round | Found | Fixed | Won't Fix (False Positives) | Needs My Input |
|---|---:|---:|---:|---:|
| **Round 1 (`audit-1`)** | 13 | 8 *(applied in fix loop)* | 2 | 3 (`C-08` keystore part, `C-09`, `C-10`, `C-11`) |
| **Round 2 (`audit-2`)** | 14 *(+1 guard FP on `tools:node="remove"`)* | 8 | 3 | 3 (+ keystore) |

### Final State of Blockers & High Findings
* `C-01` **Blocker** — Missing `PrivacyInfo.xcprivacy` -> **FIXED** (`mobile/ios/Runner/PrivacyInfo.xcprivacy` added and registered in `project.pbxproj`; Xcode archive unverified on Windows).
* `C-02` **Blocker** — Unused plugin permissions (`RECORD_AUDIO`, `READ_MEDIA_*`, `READ_EXTERNAL_STORAGE`) -> **FIXED** (stripped via `tools:node="remove"`; verified absent from merged release `AndroidManifest.xml`).
* `C-03` **High** — Cleartext HTTP fallback in release -> **FIXED** (`AppConfig` enforces HTTPS in `kReleaseMode`; release `network_security_config.xml` forbids all cleartext; localhost cleartext moved to `src/debug/`).
* `C-04` **High** — R8 minification/resource shrinking -> **FIXED** (`isMinifyEnabled = true`, `isShrinkResources = true` in `build.gradle.kts`; APK & AAB compile cleanly).
* `C-05` **High** — `ITSAppUsesNonExemptEncryption` missing -> **FIXED** (set to `false` in `Info.plist`).
* `C-08` **High** — Release signing -> **FIXED (Gradle wiring)** (`key.properties` loader + `key.properties.example`), **NEEDS MY INPUT** (create real upload keystore & `mobile/android/key.properties`).
* `C-09` **Blocker** — Legal placeholders & public Privacy Policy URL -> **NEEDS MY INPUT**.
* `C-10` **High** — Store forms, ratings, and 12-tester closed test -> **NEEDS MY INPUT**.
* `C-12`, `C-13`, `C-14` — Guard false positives (`signUpload`, `tools:node="remove"`, `checkSelfPermission`) -> **WON'T FIX**.

---

## 3. Needs My Input

1. **Legal & Contact Placeholders** (in `mobile/lib/core/constants/legal_content.dart` and `docs/convertly-legal-content.md`):
   * `[DEVELOPER NAME]` — Your legal name or company name.
   * `[SUPPORT EMAIL]` — A monitored support email address.
   * `[EFFECTIVE DATE]` — Release date (e.g. `1 December 2026` or launch date).
   * `[GOVERNING LAW]` — Jurisdiction (e.g. `"the laws of [Country/State]"`).
   * `[WEBSITE URL]` — Optional website URL (or remove the line if none).
2. **Public Privacy Policy URL (Required):** Host the finalized Privacy Policy at a public `https://` URL and enter it in Google Play Console and App Store Connect (plus Terms URL if desired).
3. **Android Upload Keystore:** Generate an upload keystore (`.jks`), back it up safely, copy `mobile/android/key.properties.example` to `mobile/android/key.properties` (gitignored), and rebuild the release AAB.
4. **Store Listing Assets:** App screenshots (phone + tablet/foldable if targeting), Google Play feature graphic (1024x500), and final store icon. Approve or adjust the drafted copy in `docs/compliance/store-listing.md`.
5. **Confirm Questionnaire Answers:**
   * Data Safety & Apple App Privacy answers in `docs/compliance/data-safety-answers.md` (especially server access log handling on Render/Supabase).
   * Content & Age Rating answers in `docs/compliance/rating-answers.md`.
6. **Developer Account Requirements (verify against current Play Console / App Store Connect):**
   * Identity verification (D-U-N-S / government ID, plus Google's Android developer identity verification rollout).
   * **Google Play 12-tester rule:** New personal Play Console accounts require a closed test with at least **12 testers opted in for 14 consecutive days** before production access.
7. **Backend Readiness Before Review:** Wake up the Render service (`https://convertly-api-27k7.onrender.com/health`), verify Supabase 24-hour cleanup cron is active, and verify a server-only conversion end-to-end before submitting.
8. **Trademark Check:** Run a trademark search on `"Convertly"` in your target markets to confirm no conflict.

---

## 4. Cannot Be Fixed in Code

* Hosting the public Privacy Policy web page.
* Filling in Google Play Console (Data Safety, IARC Content Rating, App Content) and App Store Connect (App Privacy, 2026 Age Rating, DSA trader status if shipping to EU) forms.
* Developer account identity verification and the 14-day / 12-tester closed test track.
* Approving store listing copy, screenshots, and feature graphic.
* Keeping the Render backend warm/verified during the review window.

---

## 5. Submission Checklist

### Google Play (First)
* [x] `targetSdkVersion` 36, `minSdkVersion` 24, 64-bit support, `versionCode` 1, `versionName` 1.0.0.
* [x] Unused plugin permissions (`RECORD_AUDIO`, `READ_MEDIA_*`, `READ_EXTERNAL_STORAGE`) stripped; `WRITE_EXTERNAL_STORAGE` capped at `maxSdkVersion="28"`.
* [x] R8 minification & resource shrinking enabled; `allowBackup="false"`; HTTPS-only in release.
* [x] Release APK and AAB compile cleanly (`app-release.aab` built).
* [ ] **Needs my input:** Create upload keystore + `mobile/android/key.properties` and rebuild signed AAB.
* [ ] **Needs my input:** Fill in `[DEVELOPER NAME]`, `[SUPPORT EMAIL]`, `[EFFECTIVE DATE]`, `[GOVERNING LAW]`, `[WEBSITE URL]` in `legal_content.dart`.
* [ ] **Needs my input:** Host public Privacy Policy URL and add to Play Console.
* [ ] **Needs my input:** Complete Data Safety (`docs/compliance/data-safety-answers.md`), IARC Content Rating (`docs/compliance/rating-answers.md`), store listing (`docs/compliance/store-listing.md`), and screenshots/feature graphic.
* [ ] **Needs my input / Verify before submission:** Complete developer identity verification and 12-tester / 14-day closed test (if personal account).
* [ ] **Needs my input:** Wake and test Render backend before submitting (`docs/compliance/review-notes.md`).

### Apple App Store (Second)
* [x] `PrivacyInfo.xcprivacy` added and registered in `Runner.xcodeproj/project.pbxproj`.
* [x] `ITSAppUsesNonExemptEncryption = false` set in `Info.plist`.
* [x] `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `UIFileSharingEnabled`, and `LSSupportsOpeningDocumentsInPlace` configured.
* [ ] **Verify before submission (unverified on Windows):** Build & archive on macOS with Xcode 26+, verify Xcode Privacy Report, and test on physical iPhone/iPad (including `Files > Convertly` and Document Scanner).
* [ ] **Needs my input:** Fill in legal placeholders, host public Privacy Policy URL, complete App Privacy Nutrition Labels, 2026 Age Rating, DSA trader status (if EU), and App Review notes (`docs/compliance/review-notes.md`).

---

## 6. Not Covered by Tests & Exact Build Commands

### Not Covered by Automated Tests
* Physical Android/iOS device runtime verification (camera flash, OpenCV edge detection on real angled documents, `Download/Convertly` and `Files > Convertly` open/share, R8 release runtime JSON parsing against live Render backend).
* iOS Xcode archive build and Privacy Report (Windows host).

### Exact Verification & Build Commands Used
```powershell
Set-Location mobile
dart format lib/core/config/app_config.dart test/core/config/app_config_test.dart
flutter analyze
flutter test
flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com
flutter build appbundle --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com
```
* `flutter analyze`: **0 issues**
* `flutter test`: **180 / 180 passed**
* `flutter build apk --release`: Built `mobile/build/app/outputs/flutter-apk/app-release.apk` (`128.8MB`)
* `flutter build appbundle --release`: Built `mobile/build/app/outputs/bundle/release/app-release.aab` (`100.8MB`)
