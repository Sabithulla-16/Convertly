# Re-enabling Server Tools (`SERVER_TOOLS=true`)

Convertly v1.0.0 ships as a **100% offline, on-device** app (`AppConfig.serverToolsEnabled = false`). The server-backed conversion code (`RemoteEngine`, `ApiClient`, `ServerStatusNotifier`, and repositories) remains in the codebase behind `AppConfig.serverToolsEnabled` so it can be re-enabled in a future release.

---

## 1. Compile-Time Flags
Build with both `--dart-define=SERVER_TOOLS=true` and `--dart-define=API_BASE_URL=https://<your-api-host>`:

```bash
flutter build appbundle --release --obfuscate --split-debug-info=../build-symbols \
  --dart-define=SERVER_TOOLS=true \
  --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com
```

---

## 2. Android Manifest & Network Config
In `mobile/android/app/src/main/AndroidManifest.xml`:
1. Restore `<uses-permission android:name="android.permission.INTERNET" />` (remove `tools:node="remove"`).
2. Restore `<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />` (remove `tools:node="remove"`).
3. Keep `android:networkSecurityConfig="@xml/network_security_config"` (which enforces HTTPS-only in release via `src/main/res/xml/network_security_config.xml`).

---

## 3. iOS Settings
In `mobile/ios/Runner/`:
1. Verify App Transport Security (ATS) allows only HTTPS (`NSAllowsArbitraryLoads` must remain `false` / absent).
2. Update `PrivacyInfo.xcprivacy` (`NSPrivacyCollectedDataTypes`) if server-side uploads/diagnostics are declared at the SDK level.

---

## 4. Legal, Privacy, and Store Documents to Update First
Before releasing a build with `SERVER_TOOLS=true`, you **must** update:
1. `mobile/lib/core/constants/legal_content.dart` and `docs/convertly-legal-content.md` (document file uploads, 24-hour server retention, hashed IP rate limiting, hosting/storage service providers, and network permission).
2. `docs/privacy-policy/index.html` (publish the updated Privacy Policy at your public URL).
3. `docs/compliance/data-safety-answers.md` and **Google Play Console -> Data safety** (declare uploaded files/photos and security/rate-limiting data).
4. **App Store Connect -> App Privacy** (declare "Other User Content" under Data Not Linked to the User).
5. `docs/compliance/store-listing.md` and `docs/compliance/review-notes.md` (document server-only formats, Render cold-start delay, and wake up the backend before review).
6. `docs/convertly-ui-spec.md`, `docs/convertly-release-checklist.md`, and `docs/local-capability-matrix.md`.
