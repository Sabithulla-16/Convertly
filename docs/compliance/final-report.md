# Convertly App Store Compliance Report (Local-Only v1.0.0)

**Date:** 2026-12-01  
**Branch:** `final-release`

---

## 1. Skill & Official Sources
* **Skill used:** `app-store-compliance` (rule pack **v2.5.6**, 117 dated sources verified between `2026-07-13` and `2026-11-30`).
* **Official sources verified live (2026-12-01):**
  * **Google Play Target API Level (`support.google.com`):** API 36 required for new apps and updates since 31 August 2026. Convertly targets **API 36**.
  * **Apple Privacy Manifests (`developer.apple.com`):** `PrivacyInfo.xcprivacy` mandatory since 1 May 2024.
* **Unverified on Windows:** iOS Xcode build, archive Privacy Report, and physical iPhone/iPad testing.

---

## 2. Compliance Posture (Offline / Local-Only v1.0.0)
* **Zero network permissions in release:** `INTERNET` and `ACCESS_NETWORK_STATE` removed from `mobile/android/app/src/main/AndroidManifest.xml` (`tools:node="remove"`), kept only in `debug/` and `profile/`.
* **Zero data collection:** No backend calls, no accounts, no analytics/ads/crash SDKs.
* **Legal copy finalized:** Updated in `mobile/lib/core/constants/legal_content.dart`, `docs/convertly-legal-content.md`, and `docs/privacy-policy/index.html` using the developer's details (`Sabithulla`, `sabithullasharieff16@gmail.com`, `1 December 2026`, India / Chennai).

---

## 3. Needs My Input (Store & Hosting)
1. **Host Privacy Policy:** Publish `docs/privacy-policy/index.html` via GitHub Pages or Google Sites (`docs/compliance/privacy-hosting.md`) and enter the URL in Play Console and App Store Connect.
2. **Android Upload Keystore:** Create a `.jks` keystore and gitignored `mobile/android/key.properties` before building the Play Store upload AAB.
3. **Store Assets & Listing:** Capture phone/tablet screenshots and feature graphic (1024x500), and approve `docs/compliance/store-listing.md`.
4. **Console Questionnaires:** Submit Data Safety (`docs/compliance/data-safety-answers.md`), IARC Content Rating & Apple 2026 Age Rating (`docs/compliance/rating-answers.md`), and Review Notes (`docs/compliance/review-notes.md`).
5. **Developer Account & Legal:** Complete identity verification, 12-tester / 14-day closed test (if personal Play account), Terms legal review, and `"Convertly"` trademark check.
