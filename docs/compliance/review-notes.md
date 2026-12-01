# Convertly App Review Notes (v1.0.0 — Offline / Local-Only)

## Account / Login / Network
* **No account or sign-in is required.**
* **No backend or internet connection is required.** Convertly v1.0.0 runs 100% offline on the device.

## How to Test

### 1. File Conversions (Home / Tools)
* Tap **Select Files** (or **Browse Files** / **Photos**) on **Home**, or browse categories in the **Tools** tab (**PDF Tools**, **Image Converter**, **Data Converter**, **Text & Documents**).
* **Images:** Select a PNG or JPG, choose an output format (e.g. WEBP, JPG, PNG, ICO, or PDF), and tap **Convert**.
* **PDF Tools:** Use **Merge PDF**, **Split PDF**, **Extract Pages**, **Rotate PDF**, **PDF to JPG/PNG**, **PDF to TXT**, **Protect PDF**, or **Unlock PDF**.
* **Data & Text:** Convert between CSV, JSON, XML, YAML, XLSX ↔ CSV, MD → HTML, or TXT/HTML → PDF.
* Saved outputs are written to `Downloads/Convertly` (Android) or `Files > Convertly` (iOS) and can be opened or shared directly from the Result screen.

### 2. Document Scanner (Scan Tab)
* Tap the **Scan** tab -> **Scan with Camera** (or **Upload from Gallery**).
* Capture or import an image, adjust crop corners and filters, tap **Save Changes**, then **Save Document** to export as PDF, JPG, or PNG.

## Permissions Used
* **Camera (optional):** Used only for the Document Scanner when the user taps **Scan with Camera**. If denied, **Upload from Gallery** and all file conversion tools remain fully usable.
* **Photos / Files:** Used via the system file/photo picker only when the user selects files or photos to convert or scan.
* **Storage (Android 9 / API 28 and older only):** Used only to save exported files into `Downloads/Convertly` on legacy Android devices. Android 10+ uses `MediaStore` with no storage permission required.
