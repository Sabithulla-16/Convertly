# Convertly – Complete Mobile App UI Context

> **v1.0.0 Release Mode (Offline / Local-Only):** Convertly v1.0.0 ships with `AppConfig.serverToolsEnabled = false` (`SERVER_TOOLS=false`). All conversions and Document Scanner captures run 100% on-device with no backend calls, no `ServerMonitor`, and no server-only tools (`Office Converter` and server-only pairs are hidden).

**Convertly** is a universal file conversion mobile application that allows users to convert documents, images, PDFs, Office files, text files, and structured data between supported formats.

The application follows a simple approach: users select a file, choose the desired output format, start conversion, monitor its progress, and download the converted file.

The UI is designed to be minimal, modern, intuitive, and easy to navigate.

---

# 1. Design System

All screens follow the same visual identity.

### Brand identity

- **Application name:** Convertly
- **Application type:** Universal File Converter
- **Design style:** Minimal, modern, professional utility application.
- **Primary theme:** Emerald Green + Forest Green.
- **Typography:** Inter or a similar clean sans-serif font.
- **UI style:** Rounded cards, subtle borders, simple outline icons, and comfortable spacing.

### Light theme

| Element | Color |
|---|---|
| Primary | `#059669` |
| Forest Green | `#064E3B` |
| Secondary Green | `#10B981` |
| Background | `#F8FAFC` |
| Card Background | `#FFFFFF` |
| Primary Text | `#14231D` |
| Secondary Text | `#64748B` |
| Border | `#D1FAE5` |

### Dark theme

| Element | Color |
|---|---|
| Primary | `#10B981` |
| Secondary | `#34D399` |
| Background | `#0B1511` |
| Card Background | `#11231B` |
| Elevated Card | `#183126` |
| Primary Text | `#E7F5ED` |
| Secondary Text | `#A3B8AC` |
| Border | `#254536` |

Users can select Light, Dark, or System Default from Settings.

The layout and components remain identical across both themes. Only the colors change.

---

# 2. Application Screens

The application consists of **8 UI screens**: a Splash screen shown at every launch, followed by the 7 main screens.

## Screen 00 – Splash (Local Initialization)

**Purpose:** Display the Convertly brand briefly (~2 to 3 seconds) while local app state initializes.

Convertly is offline-first: on-device conversions work immediately without a network connection, so Splash **never waits for the network** and **never displays server status, errors, or "waking" text**. A short native splash (logo on the background color) shows first while Flutter starts, followed by the in-app Splash screen.

### Contains:

1. **Brand Block**
   - Convertly logo.
   - Application name (`Convertly`) and tagline (`Universal File Converter`).

### Behavior rules

1. Initialize local state in parallel with a short minimum display time (about 2–3 seconds): theme & settings, cached `/formats` (or the bundled matrix snapshot on first launch), and local engine warm-up.
2. Start the background `ServerMonitor` service without awaiting it.
3. Navigate to Home (or Processing if a persisted remote job exists) as soon as local initialization is complete and the minimum display time has elapsed.
4. All server wake-up, connectivity listening, and `/formats` refresh logic runs in the background via `ServerMonitor` and feeds `ToolAvailability` only (locking server-only tools while offline and unlocking them live when ready).

**Main functionality:** Warm up local state and open Home cleanly within 2–3 seconds.

**Background monitor:** `ServerMonitor` (`GET /health` with exponential backoff + jitter, 10 s per-request timeout, ~90 s budget, foreground low-frequency re-check, and `GET /formats` refresh on ready).

---

## Screen 01 – Home

**Purpose:** Main entry point for file conversion.

This is the first screen users see when opening Convertly.

### Contains:

1. **Top App Bar**
   - Convertly logo.
   - Application name.
   - Settings shortcut.

2. **Welcome Section**
   - Heading: "What would you like to convert?"
   - Supporting text: "Your files, transformed in seconds."

3. **File Upload Section**
   - Select Files button.
   - Browse Files option.
   - Photos option.
   - Maximum file size information.

4. **Quick Tools**
   - PDF Tools.
   - Image Converter.
   - Office Converter.
   - Data Converter.

5. **Supported Formats**
   - PDF, JPG, PNG, WEBP, DOCX, XLSX, PPTX, CSV, JSON, etc.

6. **Bottom Navigation**
   - Home.
   - Tools.
   - Settings.

**Main functionality:** Users can select files directly or navigate to a conversion category.

---

## Screen 02 – Conversion Setup

**Purpose:** Configure the conversion before starting it.

This screen opens after the user selects a file or chooses a conversion from the Tools section.

### Contains:

1. **Header**
   - Back button.
   - Convert File title.

2. **Progress Indicator**
   - Step 2 of 3.

3. **Selected File Information**
   - File name.
   - File format.
   - File size.
   - Change file option.
   - File selection status.

4. **Conversion Format Selection**
   - Source format.
   - Conversion arrow.
   - Available output formats.

5. **Output Format Buttons**
   - Display compatible formats as selectable buttons.
   - Highlight the selected format in emerald green.
   - No duplicate dropdown selector.

6. **Conversion Information**
   - Original file remains unchanged.
   - A new converted file will be generated.

7. **Convert Button**
   - Example: Convert to DOCX.

8. **Security Information**
   - Secure file processing.

**Main functionality:** Users choose the output format and initiate conversion.

**Backend integration:** `GET /formats` provides the supported conversion pairs.

---

## Screen 03 – Conversion Processing

**Purpose:** Display the file upload and conversion status.

This screen appears after the user taps Convert File.

### Contains:

1. **Header**
   - Back button.
   - Processing File title.

2. **Progress Indicator**
   - Step 3 of 3.

3. **Processing Animation**
   - Source file icon.
   - Conversion arrow.
   - Target file icon.
   - Loading animation.

4. **Status Message**
   - Uploading file.
   - Waiting in queue.
   - Converting your file.
   - Preparing download.

5. **File Information**
   - Original filename.
   - Source format.
   - Target format.
   - File size.

6. **Conversion Progress Tracker**
   - Uploading file.
   - Processing conversion.
   - Preparing download.

7. **Information Message**
   - Conversion time depends on file size and complexity.

### Important processing states

| Backend status | UI display |
|---|---|
| Uploading | Actual upload progress |
| `queued` | Waiting in queue |
| `processing` | Converting your file |
| `done` | Navigate to Result |
| `failed` | Conversion failed |
| `expired` | Conversion expired |

If the backend is starting after being idle, the screen should show a server-connection message.

**Main functionality:** Keep users informed about the actual conversion process without displaying fake progress percentages.

---

## Screen 04 – Conversion Result

**Purpose:** Display the successfully converted file and provide download options.

This screen appears only after conversion succeeds.

### Contains:

1. **Success Illustration**
   - Converted document icon.
   - Green checkmark.

2. **Success Message**
   - "Your file is ready!"
   - "Your conversion was completed successfully."

3. **Converted File Information**
   - Converted filename.
   - Output format.
   - Completed status.
   - Source-to-target conversion summary.

4. **Download & Save Location**
   - Download File (for remote jobs; local jobs save automatically).
   - Uses the signed download URL returned by the backend and saves via the shared `FileSaver` into the `Convertly` folder (`Download/Convertly` on Android, `Documents/Convertly` on iOS).
   - Shows the saved location using the existing text style: `"Saved to Downloads/Convertly"` on Android, `"Saved in Files > Convertly"` on iOS.

5. **Share Button**
   - Opens the native mobile sharing interface when implemented.

6. **File Expiry Information**
   - Indicates that the download link is temporary.

7. **Convert Another File**
   - Returns the user to Home.

**Main functionality:** Download or share the converted file.

---

## Screen 05 – Tools

**Purpose:** Display all available conversion categories in one place.

This screen helps users discover the different capabilities of Convertly.

### Contains:

1. **Top App Bar**
   - Convertly logo.
   - Application name.

2. **Page Introduction**
   - Heading: "Explore Tools"
   - Description: "Everything you need to convert and manage your files."

3. **Search Bar**
   - Search tools or formats.

4. **Popular Conversions**
   - PDF → DOCX.
   - PNG → JPG.
   - DOCX → PDF.
   - CSV → XLSX.

5. **All Categories**

| Category | Description | Examples |
|---|---|---|
| PDF Tools | Manage PDF documents | Merge, Split, Compress, Rotate |
| Image Converter | Convert image formats | JPG, PNG, WEBP, GIF, TIFF |
| Office Converter | Convert Office documents | DOCX, XLSX, PPTX, ODT |
| Data Converter | Convert structured data | CSV, JSON, XML, YAML |
| Text & Document | Convert text and publishing formats | TXT, MD, HTML, RTF, EPUB |

6. **Bottom Navigation**
   - Home.
   - Tools.
   - Settings.

**Main functionality:** Navigate to a particular conversion category.

---

## Screen 06 – Settings

**Purpose:** Manage application preferences and view application information.

### Contains:

1. **Top App Bar**
   - Convertly logo.
   - Application name.

2. **General Settings**
   - Appearance: Light, Dark, System.
   - Language: English.
   - Haptic Feedback: On/Off.

3. **File Preferences**
   - Maximum File Size.
   - Supported Formats.

4. **About & Privacy**
   - Privacy.
   - Terms of Use.
   - About Convertly.

5. **Application Information**
   - Convertly.
   - Universal File Converter.
   - Application version.

6. **Bottom Navigation**
   - Home.
   - Tools.
   - Settings.

**Main functionality:** Manage local application preferences and access information.

---

## Screen 07 – Category Detail

**Purpose:** Display all available conversions and operations inside a selected category.

This is a reusable screen. We don't need five different designs for five categories.

The layout remains the same; only its content changes.

### Contains:

1. **Top App Bar**
   - Back button.
   - Dynamic category name.

2. **Category Introduction**
   - Category-specific icon.
   - Category title.
   - Short description.

3. **Search Bar**
   - Search conversions within the selected category.

4. **Popular Conversions**
   - Display popular conversion pairs.
   - Example: PDF → DOCX, PDF → JPG.

5. **All Available Tools**
   - Display available conversions and operations in a vertical list.
   - Each item contains an icon, name, description, and navigation arrow.

### Example: PDF Tools

| Tool | Description |
|---|---|
| Merge PDF | Combine multiple PDF files |
| Split PDF | Extract or divide PDF pages |
| Compress PDF | Reduce PDF file size |
| Rotate PDF | Change PDF page orientation |
| PDF to DOCX | Convert PDF into Word format |
| PDF to JPG | Convert PDF pages into JPG images |

These are examples of the content structure. The actual operations displayed must match backend support.

### Example: Image Converter

- PNG → JPG
- JPG → PNG
- JPG → WEBP
- PNG → WEBP
- WEBP → PNG
- GIF → PNG

### Example: Office Converter

- DOCX → PDF
- PDF → DOCX
- XLSX → CSV
- CSV → XLSX
- PPTX → PDF

### Example: Data Converter

- JSON → CSV
- CSV → JSON
- XML → JSON
- JSON → XML
- YAML → JSON

### Example: Text & Document Converter

- TXT → DOCX
- HTML → PDF
- MD → HTML
- RTF → DOCX
- EPUB → PDF

**Main functionality:** Selecting a conversion opens Screen 02 with the source and target formats already selected.

---

# 3. Complete Application Navigation

### Launch Flow

Every cold launch starts with the Splash screen:

```text
        APP LAUNCH
            |
            v
     NATIVE SPLASH (logo)
            |
            v
   SPLASH: GET /health
            |
     +------+----------------+
     |      |                |
     v      v                v
  READY   WAKING        UNREACHABLE / OFFLINE
     |      |                |
     |      +-- retry with   +-- Retry
     |          backoff           |
     |            |               +-- Continue offline (cached formats only)
     v            v
  PREFETCH GET /formats
            |
            v
          HOME
```

After launch, the application has two main navigation areas.

### Bottom Navigation

Available throughout the main application:

| Navigation | Destination |
|---|---|
| Home | Screen 01 |
| Tools | Screen 05 |
| Settings | Screen 06 |

### Conversion Workflow

The actual conversion process follows:

```text
          HOME
            |
            v
       SELECT FILE
            |
            v
    CONVERSION SETUP
            |
            v
      UPLOAD FILE
            |
            v
   CREATE CONVERSION JOB
            |
            v
       PROCESSING
            |
            v
   CHECK JOB STATUS
            |
       +----+----+
       |         |
       v         v
   SUCCESS     FAILURE
       |         |
       v         v
     RESULT    RETRY
       |
       v
 DOWNLOAD FILE
```

### Tools Navigation

```text
          TOOLS
            |
     +------+------+------+------+
     |      |      |      |      |
    PDF   IMAGE  OFFICE  DATA   TEXT
     |      |      |      |      |
     +------+------+------+------+
                   |
                   v
          CATEGORY DETAIL
                   |
                   v
           SELECT CONVERSION
                   |
                   v
          CONVERSION SETUP
```

---

# 4. Backend Integration Context

The UI must be designed around the existing Convertly backend.

| Backend API | Purpose | Related Screen |
|---|---|---|
| `GET /health` | Check whether the server is awake (no database calls) | Splash, Processing |
| `GET /formats` | Retrieve supported conversion pairs | Splash (prefetch), Home, Tools, Category Detail, Setup |
| `POST /uploads/sign` | Generate signed upload URL | Conversion Setup |
| `POST /jobs` | Create conversion job | Processing |
| `GET /jobs/{id}` | Retrieve job status and download URL | Processing, Result |

### Important implementation rules

1. Never display unsupported conversion pairs.
2. Populate compatible output formats dynamically.
3. Use signed URLs for file uploads and downloads.
4. Show actual job statuses rather than simulated progress.
5. Display the Result screen only after successful conversion.
6. Don't invent login, subscription, cloud-storage, or conversion-history functionality.
7. Keep the category detail screen reusable.
8. Check server health on the Splash screen at every cold launch, and show honest waiting states instead of a blank screen or a raw error.
9. If the server goes back to sleep while the app is open, the Processing screen reuses the same wake-up logic and message.

---

# 5. Final Screen Summary

| Screen | Name | Main responsibility |
|---|---|---|
| 00 | Splash | Server wake-up check |
| 01 | Home | File selection |
| 02 | Conversion Setup | Format selection |
| 03 | Processing | Upload and conversion status |
| 04 | Result | Download converted file |
| 05 | Tools | Discover conversion categories |
| 06 | Settings | Application preferences |
| 07 | Category Detail | Browse category-specific conversions |

### Overall product vision

Convertly should feel like a simple, reliable file-conversion utility rather than a complicated document-management platform.

The three most important design principles are:

- **Simplicity:** Users should reach their desired conversion in as few steps as possible.
- **Consistency:** Every screen should follow the same Emerald + Forest Green design system in both light and dark themes.
- **Backend accuracy:** Every visible conversion option and processing state should correspond to an actual supported backend capability.

This gives you a clear UI blueprint for implementing the complete Convertly mobile application.


---

# 6. Document Scanner (Offline On-Device Flow)

- **Entry points:** `Scan` bottom navigation tab (`Home`, `Tools`, `Scan`, `Settings`), "Document Scanner" tile in Home Quick Tools, and "Document Scanner" card in Tools (always available offline, never locked), all opening `ScannerHomeScreen` (`/scan`).
- **Screens & Flow:**
  0. `ScannerHomeScreen` (`/scan`): `BrandMark` + `Convertly` AppBar, bold `Document Scanner` header (`headlineLarge`), primary `Scan with Camera` and `Upload from Gallery` buttons, plus local `Recent scans` list (stored on device only, up to 30 items, Open / Share / Remove).
  1. `ScannerCameraScreen` (`/scanner`): Plain camera preview (no live detection overlay or auto-capture), flash toggle (`Auto`/`On`/`Off`), centered capture button, gallery multi-import, bottom thumbnail strip of revisioned edited page thumbnails (tap to edit, `X` to remove), and `Continue` to Review Scans. OpenCV (`opencv_dart`) edge detection runs on each captured/imported photo before opening Crop & Edit.
  2. `ScannerCropScreen` (`/scanner/crop/:pageId`): Four draggable corner handles (48 dp hit targets; active handle becomes a hollow ring during drag) with a `ValueNotifier`-driven custom-painted circular loupe (`2.8x`, 108 dp, pre-decoded `ui.Image`, open-center 12 dp reticle with dual dark/light strokes, semi-transparent outgoing edges, top-edge flip), Reset to Auto Crop, Full Image, Rotate, 10 pixel-accurate filters (`Original`, `Auto Enhance`, `Magic Color`, `Remove Shadows`, `Sharpen`, `Whiteboard`, `Receipt`, `Warm`, `B&W`, `Grayscale`) with lazily-cached thumbnails invalidated on crop/rotation, live GPU `ColorFilter.matrix` Brightness & Contrast sliders + coalescing isolate quality pass, Apply to This Page / Apply to All Pages / Save Changes (returns to Camera or advances gallery import queue `Photo X of Y`).
  3. `ScannerReviewScreen` (`/scanner/review`): Revisioned edited page preview (`editedPreviewPath`), horizontal thumbnail strip with reorder & delete, Add Page, Retake, Edit Page, Continue.
  4. `ScannerExportScreen` (`/scanner/export`): Editable document name (`Scan YYYY-MM-DD`), PDF / JPG / PNG format cards, Quality (Small / Balanced / High), PDF Page Size (Auto / A4 / Letter), debounced isolate size estimate, Save Document (streaming single-page PDFs + `LocalPdfOpsConverter.merge` for multi-page PDFs via shared `FileSaver` into `Convertly`), and throttled progress UI.
  5. `ScannerSuccessScreen` (`/scanner/success`): "Document Saved", file details & location, Share Document, Open Document, and Scan Another Document.
