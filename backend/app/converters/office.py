"""Office document conversions via LibreOffice headless and python-pptx -> python-docx."""

import asyncio
import io
import logging
import os
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Any

import psutil

from app.converters.base import BaseConverter, ConversionError, ConversionResult
from app.core.limits import kill_process_group, make_subprocess_resource_limiter

logger = logging.getLogger(__name__)
_SOFFICE_PROCESS_NAMES = frozenset({"soffice", "soffice.bin", "oosplash"})


def cleanup_leftover_soffice_processes() -> int:
    """Terminate any orphaned LibreOffice processes left behind on startup."""
    killed = 0
    for proc in psutil.process_iter(["pid", "name"]):
        try:
            name = (proc.info.get("name") or "").lower()
            if name in _SOFFICE_PROCESS_NAMES:
                proc.kill()
                killed += 1
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue
    if killed:
        logger.warning("Cleaned up %d leftover soffice process(es) on startup.", killed)
    return killed

_LIBREOFFICE_PAIRS: set[tuple[str, str]] = {
    # Presentations
    ("ppt", "pdf"),
    ("pptx", "pdf"),
    ("ppt", "pptx"),
    ("odp", "pdf"),
    ("odp", "pptx"),
    ("pptx", "odp"),
    # Word documents
    ("doc", "pdf"),
    ("docx", "pdf"),
    ("doc", "docx"),
    ("docx", "odt"),
    ("docx", "rtf"),
    ("docx", "txt"),
    ("docx", "html"),
    ("odt", "pdf"),
    ("odt", "docx"),
    ("odt", "rtf"),
    ("odt", "txt"),
    ("odt", "html"),
    ("html", "pdf"),
    # Spreadsheets
    ("xls", "pdf"),
    ("xlsx", "pdf"),
    ("xls", "xlsx"),
    ("xlsx", "csv"),
    ("csv", "xlsx"),
    ("ods", "pdf"),
    ("ods", "xlsx"),
    ("ods", "csv"),
    ("xlsx", "ods"),
}


class OfficeConverter(BaseConverter):
    """Converts Office documents using LibreOffice headless and python-pptx."""

    name = "office_libreoffice"
    _lock = asyncio.Lock()

    def __init__(
        self,
        *,
        enable_libreoffice: bool = True,
        libreoffice_path: str = "",
        timeout_seconds: int = 90,
    ) -> None:
        self._enable_libreoffice = enable_libreoffice
        self._libreoffice_path = libreoffice_path
        self._timeout_seconds = timeout_seconds

    def resolve_soffice_binary(self) -> str | None:
        """Locate the soffice executable if LibreOffice support is enabled."""
        if not self._enable_libreoffice:
            return None
        if self._libreoffice_path:
            return shutil.which(self._libreoffice_path) or (
                self._libreoffice_path if Path(self._libreoffice_path).exists() else None
            )
        return shutil.which("soffice")

    def supported_pairs(self) -> set[tuple[str, str]]:
        pairs: set[tuple[str, str]] = {("pptx", "docx")}
        if self._enable_libreoffice and self.resolve_soffice_binary() is not None:
            pairs.update(_LIBREOFFICE_PAIRS)
        return pairs

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        src_ext = input_path.suffix.lower().lstrip(".")
        dst_ext = output_path.suffix.lower().lstrip(".")

        if src_ext == "pptx" and dst_ext == "docx":
            return await asyncio.to_thread(self._pptx_to_docx, input_path, output_path)

        soffice_bin = self.resolve_soffice_binary()
        if not soffice_bin:
            raise ConversionError(
                "LibreOffice (soffice) is disabled or not installed on this host."
            )

        if (src_ext, dst_ext) not in _LIBREOFFICE_PAIRS:
            raise ConversionError(f"Unsupported Office conversion: {src_ext} -> {dst_ext}")

        return await self._run_libreoffice(soffice_bin, input_path, output_path, dst_ext)

    async def _run_libreoffice(
        self,
        soffice_bin: str,
        input_path: Path,
        output_path: Path,
        dst_ext: str,
    ) -> ConversionResult:
        async with self._lock:
            profile_dir = Path(tempfile.mkdtemp(prefix="lo_profile_"))
            out_dir = output_path.parent
            env = os.environ.copy()
            env["HOME"] = str(profile_dir)
            env["XDG_CONFIG_HOME"] = str(profile_dir / ".config")
            env["XDG_CACHE_HOME"] = str(profile_dir / ".cache")
            env["SAL_USE_VCLPLUGIN"] = "svp"

            cmd = [
                soffice_bin,
                "--headless",
                "--nologo",
                "--nofirststartwizard",
                "--norestore",
                "--nodefault",
                "--nolockcheck",
                "--invisible",
                f"-env:UserInstallation={profile_dir.as_uri()}",
                "--convert-to",
                dst_ext,
                "--outdir",
                str(out_dir),
                str(input_path),
            ]
            try:
                preexec_fn = make_subprocess_resource_limiter(
                    cpu_seconds=self._timeout_seconds,
                    memory_bytes=None,
                )
                spawn_kwargs: dict[str, Any] = {
                    "stdout": asyncio.subprocess.PIPE,
                    "stderr": asyncio.subprocess.PIPE,
                    "env": env,
                }
                if not sys.platform.startswith("win"):  # pragma: no cover
                    spawn_kwargs["start_new_session"] = True
                    if preexec_fn is not None:
                        spawn_kwargs["preexec_fn"] = preexec_fn
                proc = await asyncio.create_subprocess_exec(*cmd, **spawn_kwargs)
                try:
                    stdout, stderr = await asyncio.wait_for(
                        proc.communicate(),
                        timeout=self._timeout_seconds,
                    )
                except asyncio.TimeoutError as exc:
                    await kill_process_group(proc)
                    raise ConversionError(
                        f"LibreOffice conversion timed out after {self._timeout_seconds}s."
                    ) from exc

                if proc.returncode != 0:
                    err_text = stderr.decode("utf-8", errors="replace").strip()
                    out_text = stdout.decode("utf-8", errors="replace").strip()
                    detail = err_text or out_text or f"exit code {proc.returncode}"
                    raise ConversionError(f"LibreOffice failed: {detail}")

                produced = out_dir / f"{input_path.stem}.{dst_ext}"
                if not produced.exists():
                    candidates = [
                        p
                        for p in out_dir.iterdir()
                        if p.is_file()
                        and p != input_path
                        and p.suffix.lower().lstrip(".") == dst_ext.lower()
                    ]
                    if candidates:
                        produced = candidates[0]
                    else:
                        err_text = stderr.decode("utf-8", errors="replace").strip()
                        out_text = stdout.decode("utf-8", errors="replace").strip()
                        detail = err_text or out_text or "no stdout/stderr"
                        raise ConversionError(
                            f"LibreOffice finished without producing an output file ({detail})."
                        )
                if produced != output_path:
                    produced.replace(output_path)

                return ConversionResult(output_path=output_path)
            finally:
                shutil.rmtree(profile_dir, ignore_errors=True)

    def _pptx_to_docx(self, input_path: Path, output_path: Path) -> ConversionResult:
        """Best-effort PPTX -> DOCX extraction of slide text, tables, and images."""
        from docx import Document as DocxDocument
        from docx.shared import Inches
        from pptx import Presentation

        prs = Presentation(str(input_path))
        doc = DocxDocument()

        for slide_idx, slide in enumerate(prs.slides, start=1):
            doc.add_heading(f"Slide {slide_idx}", level=2)
            for shape in slide.shapes:
                if shape.has_text_frame:
                    for paragraph in shape.text_frame.paragraphs:
                        text = paragraph.text.strip()
                        if text:
                            doc.add_paragraph(text)
                if shape.has_table:
                    table_data = shape.table
                    doc_table = doc.add_table(
                        rows=len(table_data.rows),
                        cols=len(table_data.columns),
                    )
                    for r_idx, row in enumerate(table_data.rows):
                        for c_idx, cell in enumerate(row.cells):
                            doc_table.cell(r_idx, c_idx).text = cell.text.strip()
                if shape.shape_type == 13:  # Picture
                    image_stream = io.BytesIO(shape.image.blob)
                    try:
                        doc.add_picture(image_stream, width=Inches(4.5))
                    except Exception:
                        pass

        doc.save(str(output_path))
        return ConversionResult(
            output_path=output_path,
            warnings=[
                "best-effort: PPTX to DOCX extracts slide text, tables, and images "
                "and may not preserve slide layouts."
            ],
        )
