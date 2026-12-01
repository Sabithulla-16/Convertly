# Convertly Final Release Audit — Round 1 (`audit-1`)

**Date:** 2026-12-01  
**Branch:** `final-release`  
**Scope:** `mobile/lib`, `mobile/test`, `mobile/android`, `mobile/ios`, `pubspec.yaml`, `pubspec.lock`, manifests, `Info.plist`, assets, `docs/`.

---

## Findings Table (Areas A–I)

| ID | Area | Finding | Evidence (File & Line / Output) | Severity | Decision |
|---|---|---|---|---|---|
| `F-01` | A. Build & Release | `README.md` missing at repo root and `docs/README.md` docs index missing. | `Test-Path README.md` -> `False`; `Test-Path docs/README.md` -> `False` | Medium | **FIX** |
| `F-02` | B. Tool Correctness | No automated test comparing `LocalCapabilitiesCatalog` formats against `docs/compliance/store-listing.md`. | `mobile/test/core/config/local_only_mode_test.dart` | Medium | **FIX** |
| `F-03` | A. Build & Release | `mobile/android/key.properties` not present on disk (expected; gitignored); release artifacts use debug fallback signing until developer creates keystore. | `mobile/android/app/build.gradle.kts:41-46` | Blocker *(for Play upload)* | **NEEDS MY INPUT** |
| `F-04` | A. Build & Release | iOS Xcode archive build, `PrivacyInfo.xcprivacy` report, and physical iOS testing cannot run on Windows. | Windows host environment | High *(iOS)* | **NEEDS MY INPUT** *(unverified on iOS)* |
| `F-05` | F. UX & Accessibility | Light-mode `onPrimary` (`#FFFFFF`) on `primary` (`#059669`) has ~3.77:1 contrast (passes 3:1 large/bold button text; below 4.5:1 for small normal text). | `mobile/lib/core/theme/app_colors.dart:55,64` | Low | **WON'T FIX** — Preserving existing UI design tokens per brief; buttons use bold/semi-bold 14–16pt text. |
| `F-06` | A. Build & Release | `flutter pub outdated` lists 14 direct dependencies with newer versions on pub.dev (e.g. `flutter_riverpod 3.5.0`, `go_router 18.1.5`). | `flutter pub outdated` | Low | **WON'T FIX** — Current locked versions compile cleanly, pass 184/184 tests, and have permissive licenses (MIT/BSD/Apache-2.0). |
| `F-07` | G. Operations | Missing `docs/final-release/open-decisions.md`, `runbook.md`, and `smoke-test.md`. | `docs/final-release/` | Medium | **FIX** |

---

## Verification Summary by Area
- **A. Build & Release:** `version: 1.0.0+1`, `applicationId: com.convertly.convertly_mobile`, `PRODUCT_BUNDLE_IDENTIFIER: com.convertly.convertlyMobile`, `targetSdkVersion="36"`, `minSdkVersion="24"`, R8 + resource shrinking enabled, `/debug/theme` gated by `kDebugMode`, zero secrets in `mobile/` or git, `GoogleFonts.config.allowRuntimeFetching = false`.
- **B. Tool Correctness:** Every visible tool in `LocalCapabilitiesCatalog` has a registered handler in `LocalConvertersRegistry` and fixture conversion tests (`local_converters_test.dart`, `local_ico_converter_test.dart`, `local_pdf_to_images_test.dart`, `local_webp_converter_test.dart`, `scanner_export_success_test.dart`).
- **C. Stability & Resource Safety:** `FlutterError.onError`, `PlatformDispatcher.instance.onError`, `runZonedGuarded`, and `ErrorWidget.builder` (`_ReleaseErrorFallback`) configured in `main.dart`. Controllers/timers/subscriptions/isolates disposed/cancelled cleanly; temp files & orphaned scanner sessions cleaned at startup and in `finally`.
- **D. Performance:** Startup initializes local state only (~2.2s splash); image/PDF/OpenCV work runs in `Isolate.run` / `LocalEngine` worker isolate; `ScannerCropScreen` uses `ValueNotifier` + `RepaintBoundary` (`0` full-screen rebuilds across 100 drag moves). Real frame rate, startup time, and live camera behavior are **not covered by tests**.
- **E. Security & Privacy:** Zero `INTERNET` / `ACCESS_NETWORK_STATE` permissions in release `AndroidManifest.xml`; `android:allowBackup="false"`; `FileProvider` `exported="false"`; filename sanitization & path-traversal stripping in `DeviceFileSaver`; ZIP creation only (no ZIP extraction of untrusted archives); passwords obscured and cleared in memory.
- **F. UX & Accessibility:** Loading/empty/error states present; 48 dp touch targets, `Semantics` labels, 200% text scaling, Light/Dark parity, and `SemanticsService.sendAnnouncement` verified in widget tests.
- **H. Tests & Quality Gates:** `flutter analyze` (0 issues), `flutter test` (184/184 green).
