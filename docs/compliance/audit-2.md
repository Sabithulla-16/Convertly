# Convertly App Store Compliance Audit — Round 2 (`audit-2`)

**Date:** 2026-12-01  
**Branch:** `compliance-fixes`  
**Skill:** `app-store-compliance` (rule pack `v2.5.6`)

---

## 1. Re-Audit Summary

* **Guard Summary:** `critical=1` (false positive), `high=4` (2 false positives, 2 console/hosting items), `medium=2` (console/account items).
* **Code-fixable Blockers / Highs Remaining:** **0**
* **Merged Release `AndroidManifest.xml` Verified:** Only `INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA`, `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`), and `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` remain; `android:allowBackup="false"`, `targetSdkVersion="36"`, `minSdkVersion="24"`, `android.hardware.camera.any` `required="false"`.
* **Verification Gates:** `dart format` clean, `flutter analyze` (0 issues), `flutter test` (180/180 passed), `flutter build apk --release` (`128.8 MB`), `flutter build appbundle --release` (`100.8 MB`).

---

## 2. Findings Table (Round 2)

| ID | Area | Store | Finding | Evidence (File & Line) | Severity | Decision |
|---|---|---|---|---|---|---|
| `C-01` | Privacy Manifest | Apple | `PrivacyInfo.xcprivacy` added and registered in `project.pbxproj`. | `mobile/ios/Runner/PrivacyInfo.xcprivacy`; `mobile/ios/Runner.xcodeproj/project.pbxproj` | **Blocker** | **FIXED** *(iOS build unverified on Windows)* |
| `C-02` | Permissions (Merged Manifest) | Google | Unused `RECORD_AUDIO`, `READ_MEDIA_*`, and `READ_EXTERNAL_STORAGE` stripped via `tools:node="remove"`; verified absent from merged release manifest. | `mobile/android/app/src/main/AndroidManifest.xml:8-12`; `merged_manifest/release` | **Blocker** | **FIXED** |
| `C-03` | Network / Cleartext | Both | `AppConfig` enforces HTTPS in `kReleaseMode`; release `network_security_config.xml` forbids all cleartext (`debug/` keeps localhost). | `mobile/lib/core/config/app_config.dart`; `mobile/android/app/src/main/res/xml/network_security_config.xml` | **High** | **FIXED** |
| `C-04` | Release Optimization (R8) | Google | `isMinifyEnabled = true` and `isShrinkResources = true` enabled; APK & AAB compile cleanly. | `mobile/android/app/build.gradle.kts:49-50` | **High** | **FIXED** |
| `C-05` | Export Compliance | Apple | `ITSAppUsesNonExemptEncryption = false` added to `Info.plist`. | `mobile/ios/Runner/Info.plist:11-12` | **High** | **FIXED** |
| `C-06` | Hardware Feature Flag | Google | `android.hardware.camera.any` explicitly set `android:required="false"`. | `mobile/android/app/src/main/AndroidManifest.xml:17-20` | **Medium** | **FIXED** |
| `C-07` | Backup Exclusion | Google | `android:allowBackup="false"` set on `<application>`. | `mobile/android/app/src/main/AndroidManifest.xml:29` | **Medium** | **FIXED** |
| `C-08` | Release Signing | Google | `build.gradle.kts` loads `android/key.properties` when present; `key.properties.example` added. | `mobile/android/app/build.gradle.kts:10-14,35-50` | **High** | **FIXED** (wiring) / **NEEDS MY INPUT** (keystore) |
| `C-09` | Privacy Policy URL & Legal Placeholders | Both | Placeholders in `legal_content.dart` / `docs/convertly-legal-content.md`; public Privacy Policy URL not yet hosted. | `mobile/lib/core/constants/legal_content.dart:14-18` | **Blocker** | **NEEDS MY INPUT** |
| `C-10` | Store Forms & Questionnaires | Both | Data Safety, Apple App Privacy, IARC Content Rating, Apple 2026 Age Rating, and 12-tester/14-day closed test (if new personal Play account). | `docs/compliance/data-safety-answers.md`, `rating-answers.md` | **High** | **NEEDS MY INPUT** |
| `C-11` | Backend Readiness & Trademark | Both | Render backend warm-up before review; `"Convertly"` trademark check. | `docs/compliance/review-notes.md` | **Medium** | **NEEDS MY INPUT** |
| `C-12` | Account Deletion (False Positive) | Apple | Guard matched `signUpload` at `remote_engine.dart:286`. | `mobile/lib/core/services/remote_engine.dart:286` | **Blocker** (guard) | **WON'T FIX** — No user accounts or login exist. |
| `C-14` | Photo/Video Declaration (False Positive) | Google | Guard matched `tools:node="remove"` line for `READ_MEDIA_IMAGES` in `AndroidManifest.xml:9`. | `mobile/android/app/src/main/AndroidManifest.xml:9`; `merged_manifest/release` | **High** (guard) | **WON'T FIX** — `tools:node="remove"` strips the permission; merged release manifest has zero `READ_MEDIA_*` permissions. |
| `C-13` | Runtime Permissions (False Positive) | Google | Guard matched `MainActivity.kt:107` (`ContextCompat.checkSelfPermission`). | `mobile/android/app/src/main/kotlin/com/convertly/convertly_mobile/MainActivity.kt:104-145` | **High** (guard) | **WON'T FIX** — Already checked dynamically at runtime on API <= 28 only with graceful denial handling. |
