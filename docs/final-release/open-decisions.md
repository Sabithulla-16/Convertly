# Convertly Open Decisions (v1.0.0 Offline / Local-Only)

## 1. Crash Reporting
- **Recommended default for v1.0.0:** **None (no crash-reporting SDK).**
- **Why:** Convertly v1.0.0 has **no `INTERNET` permission** in release and declares **"Data Not Collected"** in Google Play Data Safety, Apple App Privacy, and `docs/privacy-policy/index.html`.
- **Trade-off:** Crashes on user devices are not automatically uploaded; users report issues by emailing `sabithullasharieff16@gmail.com` or through Google Play / App Store crash vitals (OS-level opt-in telemetry).
- **If added later:** You must restore `INTERNET` in `AndroidManifest.xml`, declare the crash-reporting SDK in `legal_content.dart`, `docs/convertly-legal-content.md`, `docs/privacy-policy/index.html`, Google Play Data Safety, and Apple App Privacy before releasing.

## 2. Android Auto-Backup (`android:allowBackup`)
- **Decision applied:** `android:allowBackup="false"` in `mobile/android/app/src/main/AndroidManifest.xml`.
- **Why:** Prevents ADB/cloud auto-backup of local Recent Scans records (`ScanRecordStore` JSON) and cached first-page thumbnails, matching the Privacy Policy statement that uninstalling removes app data.
- **Trade-off:** Theme and haptic preferences reset on a new device.

## 3. Re-enabling Server Tools
- **Decision applied:** `AppConfig.serverToolsEnabled` defaults to `false`. See `docs/server-tools-reenable.md` for the full checklist before enabling `SERVER_TOOLS=true`.
