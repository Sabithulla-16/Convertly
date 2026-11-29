# Convertly Local Capability Matrix

This document classifies every conversion tool in Convertly into:
- **Class A (`LOCAL`)**: Runs 100% on-device in a background isolate, streams from disk, never uploads even when online.
- **Class B (`SERVER-ONLY`)**: Runs on the remote backend only (LibreOffice / Pandoc-class conversions). Visible but locked (`Needs internet`) while offline; unlocks automatically when the server is ready.
- **Class C (`LOCAL WITH QUALITY CAVEAT`)**: Runs locally with a simplified/best-effort caveat.

## Package Licenses & Eligibility
All on-device packages are **permissive open-source** (MIT / BSD-3-Clause / Apache-2.0) with **no revenue or team-size limits**:
- `image` (MIT)
- `pdf` (Apache-2.0)
- `pdfrx` (MIT)
- `printing` (Apache-2.0)
- `csv` (MIT)
- `xml` (MIT)
- `yaml` (MIT)
- `markdown` (BSD-3-Clause)
- `excel` (MIT)
- `archive` (Apache-2.0)
- `crypto` (BSD-3-Clause)

*Syncfusion PDF was intentionally avoided due to its Community License revenue/team limits (\$1M revenue / 5 developers).*

## Classification Matrix

| Tool / Pair | Class | Engine / Package | Per-Op Limits | Notes |
|---|---|---|---|---|
| `json` ↔ `csv` ↔ `xml` ↔ `yaml`/`yml` | Class A (`LOCAL`) | `dart:convert`, `csv`, `xml`, `yaml` | 25 MB | Pure Dart in isolate |
| Raster Images (`jpg`, `jpeg`, `png`, `gif`, `bmp`, `tiff`, `ico`, `webp` decode) + options | Class A (`LOCAL`) | `image` | 30 MB | Supports quality, resize, rotate, EXIF strip |
| `svg` → `png` | Class A (`LOCAL`) | `flutter_svg` | 15 MB | Local vector rasterization |
| `images_to_pdf` | Class A (`LOCAL`) | `image` + `pdf` | 25 images, 80 MB total | EXIF orientation baked; `Balanced` default (2200 px, Q82) |
| `merge_pdf` | Class A (`LOCAL`) | Pure-Dart PDF builder | 50 MB/file, 100 MB total, 300 pages | Object IDs remapped cleanly |
| `split_pdf` | Class A (`LOCAL`) | Pure-Dart PDF builder + `archive` | 50 MB, 300 pages | Outputs ZIP of PDFs |
| `extract_pdf` | Class A (`LOCAL`) | Pure-Dart PDF builder | 50 MB, 300 pages | Outputs subset PDF |
| `rotate_pdf` | Class A (`LOCAL`) | Pure-Dart PDF builder | 50 MB, 300 pages | Updates `/Rotate` on selected pages |
| `protect_pdf` / `unlock_pdf` | Class A (`LOCAL`) | Pure-Dart RC4-128 + `crypto` | 50 MB, 300 pages | Password in memory only; never logged or persisted |
| `pdf_to_jpg` / `pdf_to_png` | Class A (`LOCAL`) | `pdfrx` (PDFium) + `image` + `archive` | 50 MB, 100 pages | Page-by-page render to ZIP |
| `pdf_to_txt` | Class A (`LOCAL`) | `pdfrx` (PDFium) + fallback | 50 MB, 300 pages | UTF-8 text extraction |
| `xlsx` ↔ `csv` | Class A (`LOCAL`) | `excel` + `csv` | 25 MB | First sheet exported/imported |
| `md` → `html` | Class A (`LOCAL`) | `markdown` | 15 MB | GitHub-flavored Markdown |
| `txt` → `pdf` | Class A (`LOCAL`) | `pdf` | 15 MB, 200 pages | Paginated A4 PDF |
| `compress_pdf` | Class C (`LOCAL WITH CAVEAT`) | Local / Policy | 50 MB, 200 pages | Policy-controlled |
| `html` → `pdf` | Class C (`LOCAL WITH CAVEAT`) | `printing` + fallback | 15 MB, 100 pages | Simplified layout in headless fallback |
| Office → PDF (`doc`, `docx`, `ppt`, `pptx`, `xls`, `xlsx`, `odt`, `ods`, `odp`) | Class B (`SERVER-ONLY`) | Backend LibreOffice | 15 MB | Locked offline |
| Old-to-New Office (`doc`→`docx`, `ppt`→`pptx`, `xls`→`xlsx`, `xls`→`csv`) | Class B (`SERVER-ONLY`) | Backend LibreOffice | 15 MB | Locked offline |
| `docx` → `odt` / `rtf` / `txt` / `html` / `epub` / `md` | Class B (`SERVER-ONLY`) | Backend LibreOffice / Pandoc | 15 MB | Locked offline |
| `pdf` → `docx`, `pptx` → `docx` | Class B (`SERVER-ONLY`) | Backend `pdf_toolkit` / LibreOffice | 15–50 MB | Best-effort layout warning |
| Pandoc / EPUB (`txt`/`md`/`rtf`/`html`/`epub` → `docx`) | Class B (`SERVER-ONLY`) | Backend Pandoc | 15 MB | Locked offline |
