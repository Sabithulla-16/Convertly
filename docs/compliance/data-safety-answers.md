# Convertly Data Safety & App Privacy Answers (v1.0.0 — Offline / Local-Only)

> **Verified against code & build:**
> - Merged release `AndroidManifest.xml` has **no `INTERNET` permission** and **no `ACCESS_NETWORK_STATE` permission**.
> - `pubspec.lock` has **zero** analytics, advertising, tracking, or crash-reporting SDKs.
> - `AppConfig.serverToolsEnabled` is `false`; no UI widget or provider outside the compile-time guard imports or calls `ApiClient` or `RemoteEngine`.

---

## 1. Google Play Data Safety Form

| Question | Answer | Evidence / Notes |
|---|---|---|
| Does your app collect or share any of the required user data types? | **No** | All conversions and Document Scanner captures run 100% on-device; no data leaves the device. |
| Is all of the user data collected by your app encrypted in transit? | **N/A** (no data collected or transmitted) | Release APK has no `INTERNET` permission and makes zero network requests. |
| Does your app provide a way for users to request that their data is deleted? | **N/A** (no data collected) | Users can remove Recent Scans in-app or uninstall to clear all local app data. |
| Account deletion requirement | **Not applicable** | Convertly has no user accounts or sign-in. |

---

## 2. Apple App Store — App Privacy (Nutrition Labels)

* **Data Not Collected:** Select **"No, we do not collect data from this app"** in App Store Connect.
* **Tracking:** **No** (no tracking SDKs, no IDFA, no network requests).
* **Privacy Manifest (`mobile/ios/Runner/PrivacyInfo.xcprivacy`):** `NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`, and Required Reason APIs declared (`UserDefaults` `CA92.1`, `FileTimestamp` `C617.1`, `DiskSpace` `E174.1`). *(iOS Xcode Privacy Report unverified on Windows.)*
