# Convertly Final Release Work Log

**Branch:** `final-release`  
**Date:** 2026-12-01  
**Mode:** Offline / Local-Only (`AppConfig.serverToolsEnabled = false`)

---

## Part 1: Local-Only Mode (In Progress)
- Added `AppConfig.serverToolsEnabled = bool.fromEnvironment('SERVER_TOOLS', defaultValue: false)` in `mobile/lib/core/config/app_config.dart`.
- Filtered `svg->png` and `op:compress:pdf->pdf` out of `LocalCapabilitiesCatalog` when `!AppConfig.serverToolsEnabled` (no local converters exist for them in `LocalConvertersRegistry`).
- Gated `BundledFormatsSnapshot._serverPairs` and `FormatsService.loadFromDisk()` / `refresh()` behind `AppConfig.serverToolsEnabled`.
- Gated `EngineRouter.route()` / `isSupportedByAnyEngine()`, `ConversionController.hasPersistedJob` / `resumePersistedJobIfAny()` / WebP remote fallback, `ServerStatusNotifier` startup in `app_providers.dart` & `app.dart`, and `SplashScreen` network/persisted-job routing behind `AppConfig.serverToolsEnabled`.
- Updated `HomeScreen` (`_QuickToolsGrid` hides `Office Converter`), `ToolsScreen` (hides `Offline • Showing cached formats`, hides empty categories, prioritizes local popular pairs), `SupportedFormatsSheet` (plain-text `SRC → DST` grouped by category, removed engine/converter labels), `SettingsScreen` (local file size limits), and `app_router.dart` (redirects unavailable operations like `compress_pdf` to `ToolsScreen`).
- Removed `INTERNET` and `ACCESS_NETWORK_STATE` from `mobile/android/app/src/main/AndroidManifest.xml` via `tools:node="remove"` (kept in `debug/` and `profile/`).
- Wrote `docs/server-tools-reenable.md`.
- Dependency review: `dio`, `connectivity_plus`, and `web` are retained only for the guarded `SERVER_TOOLS` code path (unreachable when `SERVER_TOOLS=false` and tree-shaken in release). No unused non-guarded packages remain.

- Added `mobile/test/core/config/local_only_mode_test.dart` (verifying `AppConfig.serverToolsEnabled == false`, local catalog == `LocalConvertersRegistry`, no `api_client.dart` imports in `lib/features/`, Splash offline startup + stale job cleanup, Home/Tools hiding server tools & Office, Setup fallback on removed targets, SupportedFormatsSheet plain pairs, and `compress_pdf` unavailability).
- Disabled runtime font fetching (`GoogleFonts.config.allowRuntimeFetching = false`) in `mobile/lib/main.dart` so `google_fonts` never makes network requests offline.

---

## Part 2: Legal Content (2026-12-01)
- Updated `mobile/lib/core/constants/legal_content.dart` and `docs/convertly-legal-content.md` identically with exact developer values (`Sabithulla`, `sabithullasharieff16@gmail.com`, `1 December 2026`, `the laws of India, with the courts at Chennai, Tamil Nadu having jurisdiction`, no website).
- Removed all server/upload/24-hour deletion/hashed-IP/cold-start wording.
- **Note:** *The Terms of Use are a draft and should be reviewed by a qualified legal person before publishing.*

### Final In-App Text (Summary of Pages)
- **About Convertly:** `Convertly` / `Universal File Converter` / Version from `package_info_plus` (`1.0.0`). Explains offline on-device conversion & scanning, saving to `Convertly` (`Downloads/Convertly` on Android, `Files > Convertly` on iOS), and contact `Sabithulla` / `sabithullasharieff16@gmail.com`.
- **Privacy Policy (Effective date: 1 December 2026):** On-device processing only; no server, no account, no internet permission in release; passwords used in memory only; local preferences, recent scans list, temporary files, and saved `Convertly` outputs; zero analytics/ads/crash-reporting SDKs; Camera & Photos/Files/legacy Android <=28 Storage permissions; uninstall & data removal; children; changes; contact.
- **Terms of Use (Effective date: 1 December 2026):** Free "as is" offline utility; user rights & acceptable use; device/app limits; conversion quality disclaimer; no backup/recovery; limitation of liability; privacy reference; changes; India / Chennai, Tamil Nadu governing law; contact.

---

## Part 3: Store & Compliance Documents (2026-12-01)
- Updated `docs/compliance/data-safety-answers.md` (Data Not Collected / Not Shared / zero network permissions).
- Updated `docs/compliance/store-listing.md` (strictly local catalog conversions + Document Scanner; removed Office/PDF-to-Word/server claims).
- Updated `docs/compliance/review-notes.md` (no login, no backend, no network required; local testing steps).
- Updated `docs/compliance/rating-answers.md` and `docs/compliance/final-report.md`.
- Created `docs/privacy-policy/index.html` (self-contained static HTML with `prefers-color-scheme` light/dark, zero external requests) and `docs/compliance/privacy-hosting.md`.
- Updated `docs/convertly-ui-spec.md`, `docs/convertly-release-checklist.md`, and `docs/convertly-scanner-spec.md` for local-only v1.0.0.

---

## Part 4: Production-Readiness Audit & Fix Loop (2026-12-01)
- Completed `docs/final-release/audit-1.md` and `docs/final-release/audit-2.md` across Areas A–I.
- Fixed `F-01` (added root `README.md` and `docs/README.md`), `F-02` (added `store-listing.md` catalog-matching test in `mobile/test/core/config/local_only_mode_test.dart`), and `F-07` (added `open-decisions.md`, `runbook.md`, `smoke-test.md`).
- Committed as `d0dcf27`.

---

## Part 5: Full Rebuild & Manifest Verification (2026-12-01)
- Ran `flutter clean`, `flutter pub get`, `flutter analyze` (0 issues), and `flutter test` (`185 / 185` passed).
- Built split-per-ABI APKs (`armeabi-v7a` `30.1 MB`, `arm64-v8a` `37.2 MB`, `x86_64` `43.1 MB`) and `app-release.aab` (`82.2 MB`) with `--obfuscate --split-debug-info=...` (without `--no-tree-shake-icons`).
- Verified merged release `AndroidManifest.xml` has zero `INTERNET` / `ACCESS_NETWORK_STATE` / `READ_MEDIA_*` / `RECORD_AUDIO` permissions, `targetSdkVersion="36"`, `minSdkVersion="24"`, `allowBackup="false"`.
- Verified `ServerStatusNotifier`, `RemoteEngine`, and `ApiClient` are absent from `lib/arm64-v8a/libapp.so`.

---

## Part 6: Final Report (2026-12-01)
- Wrote `docs/final-release/final-report.md` with verdict **GO WITH CONDITIONS**.
