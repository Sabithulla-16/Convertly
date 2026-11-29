# Convertly Mobile – Physical Device Smoke Checklist

Run on a physical Android and iOS device against a live backend (`--dart-define=API_BASE_URL=https://...`).

## 1. Cold Launch & Server Wake-up
- [ ] Cold launch shows Splash (`Connecting to Convertly...`).
- [ ] Sleeping Render backend triggers `Waking up the server...` with elapsed seconds (`12 s`) and reassurance copy.
- [ ] Airplane mode on launch shows `You're offline.` + `Continue offline` (if cached `/formats` exists) and auto-resumes when reconnected.

## 2. File Selection & Validation
- [ ] **Select Files** / **Browse Files** opens OS file picker.
- [ ] **Photos** opens photo library; permission denial shows explanation + **Open Settings**.
- [ ] Renamed PDF (`.png`) triggers **File content mismatch** with one-tap **Use .pdf instead**.
- [ ] Oversized Office file (`>15 MB`) shows `"PPTX files must be under 15 MB. Yours is ... MB."`.

## 3. Setup, Processing & Result
- [ ] Screen 02 shows `"Step 2 of 3"`, middle-truncated filename, and dynamic output buttons.
- [ ] Screen 03 shows real upload `%`, then honest indeterminate `Waiting in queue` / `Converting your file`.
- [ ] Back button mid-upload prompts `"Cancel conversion?"` and aborts cleanly.
- [ ] Kill app mid-job and reopen → Splash resumes Processing for the persisted job ID.
- [ ] Screen 04 downloads to scoped Downloads (Android) / Documents (iOS), opens via `Open File`, and shares via native share sheet.
- [ ] Expiry countdown updates (`Deleted in 23h ...`).

## 4. Tools, Category Detail & Settings
- [ ] Tools search filters categories & formats; empty state offers `Clear search`.
- [ ] Category Detail shows only backend-supported pairs; tapping opens Setup preselected.
- [ ] Settings **Appearance** (Light / Dark / System) and **Haptic Feedback** persist across restarts.
- [ ] Test at `200%` system font size and landscape orientation without clipping.

## 5. Multi-File & PDF/Image Tool Operations
- [ ] **Merge PDF**: Pick 2+ PDFs, reorder via drag handle and accessible Move Up / Move Down buttons (verify `"File X of Y"` screen-reader labels and announcements), remove down to 1 blocks submit, mixed/non-PDF rejected, corrupt/encrypted PDF shows backend message + `"Remove this file and try again."`.
- [ ] **Split PDF & Extract Pages**: Split every page and Page ranges (`1-3, 4-6`) produce `.zip`; invalid range syntax shows inline error; Extract Pages produces `.pdf`.
- [ ] **Rotate PDF**: Rotate `90°` / `180°` / `270°` for All pages and Specific pages.
- [ ] **Compress PDF**: Result shows `Original` vs `New` size and displays a plain notice when the new file is not smaller.
- [ ] **Images to PDF & Image Options**: Multi-image picker reorders JPG/PNG/WEBP/HEIC; Setup `"Options"` row appears collapsed by default ONLY for image-to-image pairs.
- [ ] **Protect / Unlock PDF & PDF to JPG/PNG**: Password field is obscured with show/hide toggle; wrong-password error is clear and retryable; DPI (`36–300`) works for PDF to JPG/PNG when enabled on backend.
- [ ] **Resilience**: Airplane mode mid-upload of 2nd file in Merge shows retryable error; 503 `Retry-After` shows countdown; killing app mid-job resumes on reopen.
