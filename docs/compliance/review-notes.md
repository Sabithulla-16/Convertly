# Convertly App Review Notes (v1.0.0)

> **Important:** Before submitting to Google Play or Apple App Store, wake up the Render backend (`GET /health`) and verify it responds `200 OK` so reviewers do not hit a cold-start timeout on their first server-only conversion.

---

## Account / Login
* **No account or sign-in is required.** All features are immediately accessible on launch.

## How to Test

### 1. Offline / On-Device Features (Work immediately, no internet required)
* **Document Scanner:** Tap the **Scan** tab (bottom navigation) -> **Scan with Camera** (or **Upload from Gallery**) -> capture or select an image -> adjust corners/filters -> **Save Changes** -> **Save Document**. Exports directly to `Downloads/Convertly` (Android) or `Files > Convertly` (iOS) with zero network requests.
* **Local Image & PDF Tools:** From **Home** or **Tools**, select a local image (PNG/JPG/WEBP) or PDF for Merge, Split, Rotate, Images to PDF, or PDF to JPG/PNG. These run locally on-device.

### 2. Server-Assisted Conversions (Requires internet)
* Conversions such as **DOCX to PDF**, **XLSX to CSV** (server pairs), **PDF to DOCX** (marked best-effort), **EPUB to PDF**, and **Compress PDF** use our HTTPS backend.
* **Cold-start note:** The backend runs on shared free-tier hosting. After a period of inactivity, the first request may take **30–90 seconds** to wake up; the app automatically polls `/health` in the background and unlocks server-only tools as soon as the service is ready.
* **Retention:** Uploaded files and converted results are automatically deleted approximately 24 hours after upload.

## Permissions Used
* **Camera (optional):** Used only for the Document Scanner when the user taps **Scan with Camera**. If denied, the user can still use **Upload from Gallery** and all file conversion tools.
* **Files / Photos:** Used via the system file/photo picker only when the user selects files or photos to convert or scan.
* **Storage (Android 9 / API 28 and older only):** Used only to save exported files into `Downloads/Convertly` on legacy Android devices. Android 10+ uses `MediaStore` with no storage permission required.
