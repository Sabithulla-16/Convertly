# Convertly Mobile (Flutter)

Universal file conversion mobile app (Android, iOS, and Web preview) built with Flutter, Riverpod, `go_router`, and `dio`.

## Architecture

```text
+-------------------------------------------------------------------+
|                        Presentation (Screens)                     |
|  Splash (00) -> MainShell [Home (01) | Tools (05) | Settings (06)]|
|                 CategoryDetail (07) -> Setup (02)                 |
|                 -> Processing (03) -> Result (04)                 |
+-------------------------------------------------------------------+
                                  |
                                  v
+-------------------------------------------------------------------+
|                 Application / Core Services (Riverpod)            |
|  ServerStatusNotifier | FormatsService | ConversionController     |
|  FileValidationService | DownloadService | SettingsService        |
+-------------------------------------------------------------------+
                                  |
                                  v
+-------------------------------------------------------------------+
|                  Data Layer (Repositories & DTOs)                 |
|  HealthRepository | FormatsRepository | UploadRepository | Jobs   |
|  ApiClient (Dio + X-Request-ID + AppError) | Defensive DtoParser  |
+-------------------------------------------------------------------+
                                  |
                                  v
+-------------------------------------------------------------------+
|                 FastAPI Backend + Supabase Storage                |
|  /health  |  /formats  |  /uploads/sign  |  PUT Signed  |  /jobs  |
+-------------------------------------------------------------------+
```

## State Machine (`ConversionController`)

```text
idle -> fileSelected -> validating -> wakingServer -> uploading(progress)
  -> creatingJob -> queued <-> processing -> done
                                          -> failed (retry / change format)
                                          -> expired (24h policy)
                                          -> cancelled (CancelToken)
```

## Folder Map

```text
mobile/
  assets/images/brand_mark.svg
  lib/
    app.dart, main.dart
    core/
      config/app_config.dart
      constants/ (app_limits.dart, app_radius.dart, app_spacing.dart)
      errors/app_error.dart
      network/api_client.dart
      providers/app_providers.dart
      services/ (server_status, formats, conversion_controller, download, file_picker, settings, wakelock)
      theme/ (app_colors.dart, app_theme.dart, app_typography.dart)
      utils/ (file_format_utils.dart, haptics_helper.dart, request_id.dart)
      widgets/brand_mark.dart
    data/
      dtos/ (dto_parser, health, formats, uploads, jobs)
      repositories/ (health, formats, upload, jobs, fake_repositories [tests only])
    domain/
      models/ & state/conversion_state.dart
    features/
      splash/, home/, setup/, processing/, result/, tools/, settings/, shell/, debug/
    routing/app_router.dart
  test/ & integration_test/
```

## Running the App

### Local Backend (Android Emulator / iOS Simulator / Web)
```bash
cd mobile
flutter pub get

# Web (port 3000 matches backend CORS_ORIGINS)
flutter run -d chrome --web-port=3000 --dart-define=API_BASE_URL=http://localhost:8000

# Android Emulator (defaults to http://10.0.2.2:8000 if omitted)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000

# iOS Simulator (defaults to http://localhost:8000 if omitted)
flutter run --dart-define=API_BASE_URL=http://localhost:8000
```

### Deployed Backend (Production HTTPS)
```bash
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.convertly.example.com
flutter build ipa --release --dart-define=API_BASE_URL=https://api.convertly.example.com
```

### Android Release Signing
1. Create a keystore: `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`.
2. Add `android/key.properties` (git-ignored) and wire `signingConfigs.release` in `android/app/build.gradle.kts`.
3. `network_security_config.xml` enforces HTTPS in release and allows cleartext only for `10.0.2.2` / `localhost`.

## Quality Gates & Tests

```bash
cd mobile
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub -d flutter-tester integration_test/processing_flow_test.dart
# Against running local backend:
flutter test --no-pub -d flutter-tester integration_test/real_backend_test.dart --dart-define=API_BASE_URL=http://localhost:8000
flutter test --no-pub -d flutter-tester integration_test/pdf_and_image_tools_test.dart --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

## PDF & Image Tool Operations

Non-pair and multi-file operations are driven by `ToolOperationsCatalog` (`lib/features/tools/domain/tool_operation.dart`) and filtered dynamically against live `/formats` support:
- **PDF Tools**: Merge PDF (`merge`), Split PDF (`split` every page or page ranges into `.zip`), Extract Pages (`extract`), Rotate PDF (`rotate` 90/180/270° all or selected pages), Compress PDF (`compress` with original vs downloaded size comparison on Result), Protect PDF (`protect`), Unlock PDF (`unlock`), PDF to JPG / PNG (`images` with DPI 36–300 when `ENABLE_AGPL_PDF_TOOLS=true`).
- **Image Tools**: Images to PDF (multi-image upload with drag & accessible move-up/down reordering) and collapsed-by-default `"Options"` (`quality`, `width`, `height`, `keep_aspect`, `rotate`, `strip_metadata`) on Setup for single-file image conversions.
- **Sequential Streaming**: `ConversionController.startMultiFileConversion` signs and streams each input file sequentially from disk (`openStream`) without loading whole files into memory, and scrubs sensitive fields (`password`) from memory after job completion/failure/cancellation.
