# Convertly Physical-Phone Smoke Test Checklist (For Developer to Run)

> **Status:** Must be run on a real Android phone (and real iPhone if shipping to iOS) before store submission.

## 1. Offline & Startup
- [ ] Enable **Airplane Mode** before launching Convertly.
- [ ] Splash displays for ~2–3 seconds and opens **Home** with no errors or network prompts.
- [ ] Confirm **Office Converter** is not shown on Home or Tools.

## 2. File Conversions (Verify Output Opens in `Downloads/Convertly` / `Files > Convertly`)
- [ ] **Images:** PNG -> JPG, JPG -> WEBP, PNG -> ICO (check `Options` framing modes), Image -> PDF.
- [ ] **PDF Tools:** Merge 2+ PDFs, Split PDF (opens ZIP), Extract Pages, Rotate PDF (90°/180°/270°), PDF to JPG/PNG (1 page -> image; 2+ pages -> ZIP), PDF to TXT, Protect PDF & Unlock PDF (verify password field is obscured).
- [ ] **Data & Text:** CSV <-> JSON, XML <-> JSON, YAML -> JSON, XLSX <-> CSV, MD -> HTML, TXT -> PDF, HTML -> PDF.
- [ ] **Error handling:** Try a 0-byte file and a renamed file (e.g. `.jpg` containing PNG bytes) to verify friendly messages.

## 3. Document Scanner (`Scan` Tab)
- [ ] **Camera permission:** Deny once -> verify explanation & **Open Settings** recovery; grant -> preview opens cleanly.
- [ ] **Flash:** Test Auto / On / Off in low light.
- [ ] **Crop & Edit:** Drag corners with open-center loupe, test filters (`Magic Color`, `Remove Shadows`, `Whiteboard`, `Receipt`, `Warm`, etc.), and live Brightness/Contrast sliders.
- [ ] **Export & Recent Scans:** Export PDF and JPG/PNG -> verify saved in `Downloads/Convertly` (`Files > Convertly` on iOS), **Open** and **Share** work, and **Recent scans** updates.

## 4. Theme, Accessibility & System
- [ ] Toggle **Light**, **Dark**, and **System** themes in Settings; check contrast and no clipping.
- [ ] Set OS font size to **200%** (Largest) and verify Home, Tools, Setup, Scanner, and Settings have no text clipping.
- [ ] Open **Settings -> About / Privacy / Terms** and verify `Sabithulla`, `sabithullasharieff16@gmail.com`, `1 December 2026`, and `Version 1.0.0`.
