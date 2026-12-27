<p align="center">
  <img src="mobile/assets/images/brand_mark.svg" alt="Convertly Logo" width="112" height="112" />
</p>

<h1 align="center">Convertly</h1>

<p align="center">
  <strong>Offline-first, on-device file converter and document scanner built with Flutter.</strong>
  <br />
  No servers. No accounts. No internet permission. Everything happens privately on your device.
</p>

<p align="center">
  <a href="https://github.com/Sabithulla-16/Convertly/releases/latest">
    <img src="https://img.shields.io/github/v/release/Sabithulla-16/Convertly?style=flat-square&color=10B981&label=Release" alt="Latest Release" />
  </a>
  <a href="https://github.com/Sabithulla-16/Convertly/actions/workflows/mobile-ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/Sabithulla-16/Convertly/mobile-ci.yml?style=flat-square&label=Mobile%20CI" alt="Mobile CI" />
  </a>
  <a href="https://github.com/Sabithulla-16/Convertly/releases/latest">
    <img src="https://img.shields.io/github/downloads/Sabithulla-16/Convertly/total?style=flat-square&color=10B981&label=Downloads" alt="Total Downloads" />
  </a>
  <a href="https://github.com/Sabithulla-16/Convertly/stargazers">
    <img src="https://img.shields.io/github/stars/Sabithulla-16/Convertly?style=flat-square&color=F59E0B&label=Stars" alt="GitHub Stars" />
  </a>
  <a href="https://github.com/Sabithulla-16/Convertly/issues">
    <img src="https://img.shields.io/github/issues/Sabithulla-16/Convertly?style=flat-square&color=EF4444&label=Issues" alt="Open Issues" />
  </a>
  <img src="https://img.shields.io/github/last-commit/Sabithulla-16/Convertly?style=flat-square&color=10B981&label=Last%20Commit" alt="Last Commit" />
  <img src="https://img.shields.io/github/repo-size/Sabithulla-16/Convertly?style=flat-square&color=6366F1&label=Repo%20Size" alt="Repo Size" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.41.2-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter 3.41.2" />
  <img src="https://img.shields.io/badge/Dart-3.11%2B-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart 3.11+" />
  <img src="https://img.shields.io/badge/Riverpod-2.6-00579B?style=flat-square&logo=dart&logoColor=white" alt="Riverpod 2.6" />
  <img src="https://img.shields.io/badge/OpenCV-On--Device-5C3EE8?style=flat-square&logo=opencv&logoColor=white" alt="OpenCV On-Device" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-059669?style=flat-square&logo=android&logoColor=white" alt="Platform Android and iOS" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20Offline-064E3B?style=flat-square" alt="100% Offline" />
  <img src="https://img.shields.io/badge/INTERNET%20Permission-Removed-064E3B?style=flat-square" alt="INTERNET Permission Removed" />
  <img src="https://img.shields.io/badge/PRs-Welcome-10B981?style=flat-square" alt="PRs Welcome" />
</p>

<p align="center">
  <a href="#-download-apk"><strong>Download APK</strong></a> ·
  <a href="#-how-it-works">How It Works</a> ·
  <a href="#-supported-conversions--tools">Supported Tools</a> ·
  <a href="#-architecture">Architecture</a> ·
  <a href="#-local-setup">Local Setup</a> ·
  <a href="#-privacy--permissions">Privacy</a>
</p>

---

## Overview

**Convertly** is a fast, privacy-focused mobile app that converts images, PDFs, spreadsheets, markup, and structured data **entirely on-device** — paired with a built-in **Document Scanner** powered by OpenCV edge detection.

There is **no backend** in this repository. All conversions run locally inside isolated background workers with zero network requests, no cloud uploads, and no sign-up required.

> **100% Local-Only Architecture:** Release builds explicitly strip `INTERNET`, `ACCESS_NETWORK_STATE`, and broad storage/media permissions from the Android manifest. Your files never leave your phone.

---

## Download APK

Grab the latest prebuilt Android APK directly from the [GitHub Releases page](https://github.com/Sabithulla-16/Convertly/releases/latest):

| Architecture | File | Size | Best For |
| :--- | :--- | :---: | :--- |
| **ARM64 (Recommended)** | [app-arm64-v8a-release.apk](https://github.com/Sabithulla-16/Convertly/releases/download/v1.0.1/app-arm64-v8a-release.apk) | ~52.7 MB | Most modern Android phones & tablets |
| **ARMv7 (32-bit)** | [app-armeabi-v7a-release.apk](https://github.com/Sabithulla-16/Convertly/releases/download/v1.0.1/app-armeabi-v7a-release.apk) | ~45.6 MB | Older 32-bit Android devices |
| **x86_64** | [app-x86_64-release.apk](https://github.com/Sabithulla-16/Convertly/releases/download/v1.0.1/app-x86_64-release.apk) | ~58.6 MB | Emulators & x86_64 tablets/Chromebooks |

> Prebuilt release APKs are also stored in [`releases/`](releases/).

### Installing on Android

1. Download the APK matching your device architecture (`arm64-v8a` for almost all modern phones).
2. Open the downloaded `.apk` file from your file manager or browser notifications.
3. If prompted, allow **Install unknown apps** for that app.
4. Tap **Install** and launch **Convertly** — ready to use offline immediately.

---

## How It Works

### File Conversion Flow

1. **Pick a file or tool** from the **Home** or **Tools** tab using the system file picker (no broad storage permission required).
2. **Choose your output format & options** on the Setup screen (e.g., image quality/resize, PDF rotation, page range, or password protection).
3. **Convert in the background** — `LocalEngine` dispatches the job to a Dart isolate (`Isolate.run` / worker isolate) so the UI stays smooth at 60/120 fps.
4. **Save or share** — `DeviceFileSaver` exports finished files directly to:
   - **Android:** `Downloads/Convertly/`
   - **iOS:** `Files > Convertly/`

### Document Scanner Flow

1. **Capture** one or more pages using the in-app camera.
2. **Auto-detect edges** via `OpenCvEdgeDetector` (with automatic fallback to `GradientEdgeDetector` when needed).
3. **Adjust non-destructively** — tweak crop corners, apply filters, and tune brightness/contrast without overwriting the original capture.
4. **Export** as a multi-page **PDF** or individual **images**, with scan history stored locally as JSON via `ScanRecordStore`.

---

## Supported Conversions & Tools

Every conversion below is registered in [`LocalConvertersRegistry`](mobile/lib/core/services/local_converters/local_converters_registry.dart) and executes completely offline:

| Category | Supported Operations & Formats |
| :--- | :--- |
| **Images** | Convert between `JPG`, `JPEG`, `PNG`, `WEBP`, `GIF`, `BMP`, `TIFF`, `ICO` with optional quality, resize, aspect ratio lock, rotation, and metadata stripping |
| **Images → PDF** | Combine one or multiple raster images into a single PDF document with page reordering |
| **PDF Operations** | **Merge** PDFs · **Split** PDF into `.zip` · **Extract** pages · **Rotate** pages · **Protect** (encrypt) · **Unlock** (decrypt) |
| **PDF Export** | **PDF → JPG / PNG** page rendering · **PDF → TXT** text extraction (including FlateDecode stream fallback) |
| **Data Formats** | Bidirectional conversion across `JSON`, `CSV`, `XML`, `YAML`, `YML` |
| **Documents & Markup** | `XLSX ↔ CSV` · `Markdown (MD) → HTML` · `TXT → PDF` · `HTML → PDF` |
| **Document Scanner** | Live camera capture, OpenCV edge detection, perspective crop, filters & adjustments, streaming PDF/image export, local scan records |

---

## Architecture

Convertly follows a clean, layered Flutter architecture designed for **offline-first execution** and strict UI/compute separation.

```mermaid
flowchart TD
    subgraph UI["Presentation Layer (go_router + Riverpod)"]
        Splash["Splash"] --> Shell["MainShell (Home | Tools | Scan | Settings)"]
        Shell --> Setup["Setup & Options"]
        Setup --> Processing["Processing"]
        Processing --> Result["Result & Save/Share"]
        Shell --> Scanner["Scanner (Camera -> Crop -> Review -> Export)"]
    end

    subgraph Core["Application & Core Services"]
        Controller["ConversionController"]
        Router["EngineRouter (Local-Only)"]
        Saver["DeviceFileSaver"]
        ScanCtrl["ScannerController"]
    end

    subgraph Engine["On-Device Execution (Background Isolates)"]
        LocalEngine["LocalEngine"]
        Registry["LocalConvertersRegistry"]
        DataConv["Data Converter (csv/xml/yaml/json)"]
        ImgConv["Image Converter (image / flutter_image_compress)"]
        PdfConv["PDF Ops & Export (pdf / pdfrx / archive)"]
        DocConv["Document Converter (excel / markdown / printing)"]
        OpenCV["OpenCvEdgeDetector -> GradientEdgeDetector"]
    end

    subgraph Storage["Local Device Storage"]
        Downloads["Downloads/Convertly (Android) / Files (iOS)"]
        ScanStore["ScanRecordStore (Local JSON)"]
        Prefs["SharedPreferences"]
    end

    Setup --> Controller
    Controller --> Router --> LocalEngine --> Registry
    Registry --> DataConv
    Registry --> ImgConv
    Registry --> PdfConv
    Registry --> DocConv
    Result --> Saver --> Downloads
    Scanner --> ScanCtrl --> OpenCV
    ScanCtrl --> ScanStore
    Shell --> Prefs
```

### Key Architectural Highlights

- **State & Navigation:** `flutter_riverpod` for reactive state management + `go_router` for declarative routing across the 4-tab shell (`Home`, `Tools`, `Scan`, `Settings`).
- **Off-Main-Thread Compute:** Heavy encoding, decoding, and PDF manipulation run inside Dart isolates to prevent jank and ANRs.
- **Pure Local-Only Mode:** `AppConfig.serverToolsEnabled` defaults to `false`, routing every conversion exclusively through `LocalEngine`.
- **Single Shared Saver:** `DeviceFileSaver` handles platform-specific saving consistently across both file conversions and scanner exports.
- **Resilient Edge Detection:** `OpenCvEdgeDetector` provides accurate document boundary detection with a built-in pure-Dart `GradientEdgeDetector` fallback.

### Repository Structure

```text
Convertly/
├── .github/workflows/
│   ├── mobile-ci.yml         # Flutter analyze, test, debug APK, & tagged Release builds
│   └── frontend-ci.yml       # Optional web frontend CI
├── frontend/                 # Web frontend workspace (Next.js)
├── releases/                 # Prebuilt split-per-ABI Android release APKs
│   ├── app-arm64-v8a-release.apk
│   ├── app-armeabi-v7a-release.apk
│   └── app-x86_64-release.apk
└── mobile/                   # Flutter app (source of truth)
    ├── assets/images/
    │   └── brand_mark.svg    # App logo
    ├── lib/
    │   ├── core/
    │   │   ├── config/       # AppConfig (local-only flag)
    │   │   ├── services/     # LocalEngine, EngineRouter, DeviceFileSaver, etc.
    │   │   │   └── local_converters/
    │   │   ├── theme/        # Colors, typography, Material 3 theme
    │   │   └── widgets/      # Shared brand & availability widgets
    │   ├── data/             # Models, repositories, DTOs
    │   ├── domain/           # Core domain models & conversion state
    │   ├── features/         # home, tools, setup, processing, result, scanner, settings, shell, splash
    │   └── routing/          # go_router configuration
    ├── test/                 # Unit, widget & golden tests
    └── integration_test/     # Integration tests
```

---

## Local Setup

### Prerequisites

- **Flutter SDK:** `3.41.2` (stable channel) or compatible with **Dart `^3.11.0`**
- **Java:** JDK `17` (for Android builds)
- **Android Studio / SDK** (for Android emulator or device deployment)
- **Xcode** (macOS only, for iOS builds)

### 1. Clone & Install Dependencies

```bash
git clone https://github.com/Sabithulla-16/Convertly.git
cd Convertly/mobile
flutter pub get
```

### 2. Run the App

```bash
# Run on a connected Android/iOS device or emulator
flutter run
```

### 3. Quality Gates & Tests

```bash
cd mobile
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze --no-pub
flutter test --no-pub --exclude-tags golden
```

### 4. Build Release Artifacts (Local-Only, Obfuscated)

```bash
cd mobile

# Split-per-ABI Android APKs
flutter build apk --release --split-per-abi --no-tree-shake-icons --obfuscate --split-debug-info=../../convertly-symbols

# Android App Bundle (Google Play)
flutter build appbundle --release --no-tree-shake-icons --obfuscate --split-debug-info=../../convertly-symbols
```

> **Android Signing:** Copy `mobile/android/key.properties.example` to `mobile/android/key.properties` and fill in your keystore details before building a Play Store release. Without `key.properties`, local release builds fall back to the debug signing key for verification only.

---

## Privacy & Permissions

Convertly is engineered so that **privacy is enforced at the OS level**, not just promised in copy. In [`mobile/android/app/src/main/AndroidManifest.xml`](mobile/android/app/src/main/AndroidManifest.xml):

| Permission / Flag | Status | Reason |
| :--- | :---: | :--- |
| `INTERNET` | **Removed** | Zero network traffic — 100% offline |
| `ACCESS_NETWORK_STATE` | **Removed** | No connectivity tracking |
| `RECORD_AUDIO` | **Removed** | Not used |
| `READ_MEDIA_IMAGES` / `VIDEO` / `AUDIO` | **Removed** | Uses system file picker instead of broad library access |
| `READ_EXTERNAL_STORAGE` | **Removed** | Uses scoped storage & system picker |
| `android:allowBackup` | **`false`** | Prevents automatic cloud backup of local scan records |
| `CAMERA` | **Enabled** | Used exclusively by the on-device Document Scanner |
| `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion=28`) | **Legacy only** | Only for saving exports on Android 9 and older |

---

## CI/CD & Automated Releases

The [Mobile CI workflow](.github/workflows/mobile-ci.yml) runs on every push/PR touching `mobile/**`:

1. `flutter pub get`
2. `dart format` verification
3. `flutter analyze`
4. `flutter test` (excluding golden tests)
5. Debug APK compilation check

When a version tag matching `v*` (e.g., `v1.0.1`) is pushed, the `release_apk` job automatically:
- Builds obfuscated split-per-ABI release APKs and an App Bundle (`.aab`)
- Uploads obfuscation debug symbols as a workflow artifact
- Publishes all three APKs to the GitHub Release with auto-generated release notes

---

## Contributing

Contributions, bug reports, and feature ideas are welcome!

1. Fork the repository and create a feature branch.
2. Make your changes inside `mobile/`.
3. Run the local quality gates (`dart format`, `flutter analyze`, `flutter test`).
4. Open a Pull Request describing what changed and why.

Found an issue or want to request a format? [Open an issue](https://github.com/Sabithulla-16/Convertly/issues).

---

<p align="center">
  Built with Flutter · 100% Offline · Your files stay yours.
</p>
