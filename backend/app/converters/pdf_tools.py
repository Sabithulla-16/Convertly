"""PDF toolkit: merge, split, rotate, extract, compress, protect/unlock, and PDF exports."""

import asyncio
import shutil
import subprocess
import zipfile
from pathlib import Path
from typing import Any

from app.converters.base import BaseConverter, ConversionError, ConversionResult


def parse_page_ranges(spec: str, total_pages: int) -> list[int]:
    """Parse a 1-based page specification like '1-3,5' into 0-based page indices."""
    if not spec or not spec.strip():
        raise ConversionError("Page range specification must not be empty.")

    indices: list[int] = []
    for token in spec.split(","):
        part = token.strip()
        if not part:
            continue
        if "-" in part:
            bounds = part.split("-", 1)
            try:
                start = int(bounds[0].strip())
                end = int(bounds[1].strip())
            except ValueError as exc:
                raise ConversionError(f"Invalid page range: '{part}'") from exc
            if start < 1 or end < start or end > total_pages:
                raise ConversionError(
                    f"Page range '{part}' is out of bounds (1..{total_pages})."
                )
            indices.extend(range(start - 1, end))
        else:
            try:
                page_num = int(part)
            except ValueError as exc:
                raise ConversionError(f"Invalid page number: '{part}'") from exc
            if page_num < 1 or page_num > total_pages:
                raise ConversionError(
                    f"Page {page_num} is out of bounds (1..{total_pages})."
                )
            indices.append(page_num - 1)

    if not indices:
        raise ConversionError("No valid pages selected.")
    return indices


class PdfToolkitConverter(BaseConverter):
    """Handles PDF manipulation and PDF-to-TXT/Image/DOCX conversions."""

    name = "pdf_toolkit"

    def __init__(
        self,
        *,
        enable_agpl: bool = False,
        enable_pdf2docx: bool = True,
        max_pages: int = 200,
        max_dpi: int = 300,
    ) -> None:
        self._enable_agpl = enable_agpl
        self._enable_pdf2docx = enable_pdf2docx
        self._max_pages = max_pages
        self._max_dpi = max_dpi

    def supported_pairs(self) -> set[tuple[str, str]]:
        pairs: set[tuple[str, str]] = {
            ("pdf", "pdf"),
            ("pdf", "zip"),
            ("pdf", "txt"),
        }
        if self._enable_agpl:
            pairs.update(
                {
                    ("pdf", "png"),
                    ("pdf", "jpg"),
                    ("pdf", "jpeg"),
                    ("pdf", "webp"),
                }
            )
            if self._enable_pdf2docx:
                pairs.add(("pdf", "docx"))
        return pairs

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        opts = options or {}
        return await asyncio.to_thread(self._convert_sync, input_path, output_path, opts)

    def _convert_sync(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any],
    ) -> ConversionResult:
        dst_ext = output_path.suffix.lower().lstrip(".")

        if dst_ext == "txt":
            return self._pdf_to_txt(input_path, output_path)
        if dst_ext == "docx":
            return self._pdf_to_docx(input_path, output_path)
        if dst_ext in {"png", "jpg", "jpeg", "webp"}:
            return self._pdf_to_images(input_path, output_path, dst_ext, options)
        if dst_ext == "zip":
            action = str(options.get("action", "split")).lower()
            if action == "images":
                img_fmt = str(options.get("image_format", "png")).lower()
                return self._pdf_to_images(input_path, output_path, img_fmt, options)
            return self._split_to_zip(input_path, output_path, options)
        if dst_ext == "pdf":
            return self._handle_pdf_to_pdf(input_path, output_path, options)

        raise ConversionError(f"Unsupported PDF target format: .{dst_ext}")

    def _check_page_limit(self, count: int) -> None:
        if count > self._max_pages:
            raise ConversionError(
                f"PDF has {count} pages, exceeding the limit of {self._max_pages}."
            )

    def _handle_pdf_to_pdf(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any],
    ) -> ConversionResult:
        action = str(options.get("action", "")).lower()
        if not action:
            action = "merge" if options.get("extra_input_paths") else "compress"

        if action == "merge":
            extra = [Path(p) for p in options.get("extra_input_paths", [])]
            return self._merge([input_path, *extra], output_path)
        if action == "extract":
            return self._extract_pages(input_path, output_path, str(options.get("pages", "")))
        if action == "rotate":
            return self._rotate(
                input_path,
                output_path,
                angle=int(options.get("angle", 90)),
                pages=options.get("pages"),
            )
        if action == "compress":
            return self._compress(input_path, output_path, str(options.get("preset", "ebook")))
        if action == "protect":
            password = str(options.get("password", ""))
            if not password:
                raise ConversionError("A non-empty password is required to protect a PDF.")
            return self._protect(input_path, output_path, password)
        if action == "unlock":
            password = str(options.get("password", ""))
            return self._unlock(input_path, output_path, password)

        raise ConversionError(f"Unknown PDF action: '{action}'")

    def _merge(self, inputs: list[Path], output_path: Path) -> ConversionResult:
        import pikepdf

        merged = pikepdf.Pdf.new()
        total_pages = 0
        try:
            for path in inputs:
                with pikepdf.open(path) as src:
                    total_pages += len(src.pages)
                    self._check_page_limit(total_pages)
                    merged.pages.extend(src.pages)
            merged.save(output_path)
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to merge PDFs: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _extract_pages(
        self,
        input_path: Path,
        output_path: Path,
        pages_spec: str,
    ) -> ConversionResult:
        import pikepdf

        try:
            with pikepdf.open(input_path) as src:
                self._check_page_limit(len(src.pages))
                indices = parse_page_ranges(pages_spec, len(src.pages))
                out = pikepdf.Pdf.new()
                for idx in indices:
                    out.pages.append(src.pages[idx])
                out.save(output_path)
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to extract PDF pages: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _split_to_zip(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any],
    ) -> ConversionResult:
        import pikepdf

        ranges = options.get("ranges")
        try:
            with pikepdf.open(input_path) as src:
                total = len(src.pages)
                self._check_page_limit(total)
                if not ranges:
                    ranges = [f"{i + 1}" for i in range(total)]

                with zipfile.ZipFile(output_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                    for idx, spec in enumerate(ranges, start=1):
                        indices = parse_page_ranges(str(spec), total)
                        part_pdf = pikepdf.Pdf.new()
                        for page_idx in indices:
                            part_pdf.pages.append(src.pages[page_idx])
                        part_path = output_path.parent / f"part_{idx}.pdf"
                        part_pdf.save(part_path)
                        zf.write(part_path, arcname=f"part_{idx}.pdf")
                        part_path.unlink(missing_ok=True)
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to split PDF: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _rotate(
        self,
        input_path: Path,
        output_path: Path,
        *,
        angle: int,
        pages: str | None = None,
    ) -> ConversionResult:
        import pikepdf

        if angle % 90 != 0:
            raise ConversionError("Rotation angle must be a multiple of 90 degrees.")
        try:
            with pikepdf.open(input_path) as pdf:
                self._check_page_limit(len(pdf.pages))
                target_indices = (
                    set(parse_page_ranges(pages, len(pdf.pages)))
                    if pages
                    else set(range(len(pdf.pages)))
                )
                for idx in target_indices:
                    pdf.pages[idx].rotate(angle, relative=True)
                pdf.save(output_path)
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to rotate PDF: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _compress(
        self,
        input_path: Path,
        output_path: Path,
        preset: str = "ebook",
    ) -> ConversionResult:
        import pikepdf

        gs_bin = shutil.which("gs") if self._enable_agpl else None
        if gs_bin:
            gs_preset = preset if preset in {"screen", "ebook", "printer", "prepress"} else "ebook"
            cmd = [
                gs_bin,
                "-sDEVICE=pdfwrite",
                "-dCompatibilityLevel=1.4",
                f"-dPDFSETTINGS=/{gs_preset}",
                "-dNOPAUSE",
                "-dQUIET",
                "-dBATCH",
                f"-sOutputFile={output_path}",
                str(input_path),
            ]
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=60, check=False)
            if proc.returncode == 0 and output_path.exists():
                return ConversionResult(output_path=output_path)

        try:
            with pikepdf.open(input_path) as pdf:
                self._check_page_limit(len(pdf.pages))
                pdf.remove_unreferenced_resources()
                pdf.save(
                    output_path,
                    compress_streams=True,
                    object_stream_mode=pikepdf.ObjectStreamMode.generate,
                )
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to compress PDF: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _protect(
        self,
        input_path: Path,
        output_path: Path,
        password: str,
    ) -> ConversionResult:
        import pikepdf

        try:
            with pikepdf.open(input_path) as pdf:
                self._check_page_limit(len(pdf.pages))
                pdf.save(
                    output_path,
                    encryption=pikepdf.Encryption(owner=password, user=password, R=6),
                )
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to password-protect PDF: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _unlock(
        self,
        input_path: Path,
        output_path: Path,
        password: str,
    ) -> ConversionResult:
        import pikepdf

        try:
            with pikepdf.open(input_path, password=password) as pdf:
                self._check_page_limit(len(pdf.pages))
                pdf.save(output_path)
        except pikepdf.PasswordError as exc:
            raise ConversionError("Incorrect PDF password.") from exc
        except pikepdf.PdfError as exc:
            raise ConversionError(f"Failed to unlock PDF: {exc}") from exc
        return ConversionResult(output_path=output_path)

    def _pdf_to_txt(self, input_path: Path, output_path: Path) -> ConversionResult:
        if self._enable_agpl:
            import fitz

            with fitz.open(input_path) as doc:
                self._check_page_limit(len(doc))
                text = "\n\n".join(page.get_text("text") for page in doc)
            output_path.write_text(text, encoding="utf-8")
            return ConversionResult(output_path=output_path)

        from pypdf import PdfReader

        reader = PdfReader(str(input_path))
        self._check_page_limit(len(reader.pages))
        text = "\n\n".join(page.extract_text() or "" for page in reader.pages)
        output_path.write_text(text, encoding="utf-8")
        return ConversionResult(output_path=output_path)

    def _pdf_to_images(
        self,
        input_path: Path,
        output_path: Path,
        image_format: str,
        options: dict[str, Any],
    ) -> ConversionResult:
        if not self._enable_agpl:
            raise ConversionError(
                "PDF to image rendering requires ENABLE_AGPL_PDF_TOOLS=true (PyMuPDF)."
            )
        import fitz

        dpi = int(options.get("dpi", 150))
        if dpi < 36 or dpi > self._max_dpi:
            raise ConversionError(
                f"Requested DPI ({dpi}) must be between 36 and {self._max_dpi}."
            )
        zoom = dpi / 72.0
        matrix = fitz.Matrix(zoom, zoom)

        with fitz.open(input_path) as doc:
            self._check_page_limit(len(doc))
            if len(doc) == 1 and output_path.suffix.lower() != ".zip":
                pix = doc[0].get_pixmap(matrix=matrix)
                pix.save(str(output_path))
                return ConversionResult(output_path=output_path)

            zip_target = (
                output_path
                if output_path.suffix.lower() == ".zip"
                else output_path.with_suffix(".zip")
            )
            with zipfile.ZipFile(zip_target, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                for idx, page in enumerate(doc, start=1):
                    pix = page.get_pixmap(matrix=matrix)
                    img_path = zip_target.parent / f"page_{idx}.{image_format}"
                    pix.save(str(img_path))
                    zf.write(img_path, arcname=img_path.name)
                    img_path.unlink(missing_ok=True)
            return ConversionResult(output_path=zip_target)

    def _pdf_to_docx(self, input_path: Path, output_path: Path) -> ConversionResult:
        if not self._enable_pdf2docx:
            raise ConversionError("PDF to DOCX conversion is disabled (ENABLE_PDF2DOCX=false).")
        if not self._enable_agpl:
            raise ConversionError(
                "PDF to DOCX conversion requires ENABLE_AGPL_PDF_TOOLS=true (pdf2docx/PyMuPDF)."
            )
        from pdf2docx import Converter

        cv = Converter(str(input_path))
        try:
            cv.convert(str(output_path))
        finally:
            cv.close()
        return ConversionResult(
            output_path=output_path,
            warnings=[
                "best-effort: PDF to DOCX layout conversion may not preserve complex formatting."
            ],
        )
