# Convertly

**Convertly** is an offline-first, on-device file converter and document scanner built with Flutter.

> **v1.0.0 Release Mode:** Runs **100% offline / local-only** (`AppConfig.serverToolsEnabled = false`). All visible conversions and Document Scanner captures execute on-device with no backend calls, no account, and no `INTERNET` permission in release builds.

---

## Prebuilt Release APKs (`releases/`)
* `releases/app-arm64-v8a-release.apk` — 64-bit ARM (recommended for modern Android phones)
* `releases/app-armeabi-v7a-release.apk` — 32-bit ARM (older Android phones)
* `releases/app-x86_64-release.apk` — 64-bit x86

## Architecture (`mobile/`)
- **State & Routing:** `flutter_riverpod` + `go_router` (4-tab shell: `Home`, `Tools`, `Scan`, `Settings`).
- **On-Device Conversion Engine (`LocalEngine` + `LocalConvertersRegistry`):**
  - Background worker isolate + `Isolate.run` for images (`image`, `flutter_image_compress`), PDFs (`pdf`, `pdfrx`, pure-Dart PDF builder), structured data (`csv`, `xml`, `yaml`, `dart:convert`), spreadsheets (`excel`), and text/markup (`markdown`, `printing`).
  - Single shared `DeviceFileSaver` saving to `Downloads/Convertly` (Android) and `Files > Convertly` (iOS).
- **Document Scanner:** `camera` + `opencv_dart` (`OpenCvEdgeDetector` -> `GradientEdgeDetector` fallback), non-destructive crop/filters/adjustments, streaming PDF/image export, and local JSON `ScanRecordStore`.

## Setup, Run, Test & Build
```powershell
cd mobile
flutter pub get
flutter analyze
flutter test
```

### Release Builds (Local-Only, Obfuscated)
```powershell
cd mobile
flutter build apk --release --split-per-abi --no-tree-shake-icons --obfuscate --split-debug-info=../../convertly-symbols
flutter build appbundle --release --no-tree-shake-icons --obfuscate --split-debug-info=../../convertly-symbols
```
*(Configure `mobile/android/key.properties` from `mobile/android/key.properties.example` before signing for Google Play.)*
