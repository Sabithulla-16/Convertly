"""Text and markup conversions via Pandoc (pypandoc)."""

import asyncio
import shutil
from pathlib import Path
from typing import Any

from app.converters.base import BaseConverter, ConversionError, ConversionResult

_PANDOC_FORMAT_MAP: dict[str, str] = {
    "md": "markdown",
    "html": "html",
    "docx": "docx",
    "epub": "epub",
    "rtf": "rtf",
    "txt": "plain",
    "tex": "latex",
}


class PandocConverter(BaseConverter):
    """Converts between Markdown, HTML, DOCX, EPUB, RTF, TXT, and LaTeX."""

    name = "pandoc_markup"

    def __init__(self, *, enable_pandoc: bool = True) -> None:
        self._enable_pandoc = enable_pandoc

    def is_available(self) -> bool:
        """Return True if Pandoc is enabled and the pandoc binary is on PATH."""
        return self._enable_pandoc and shutil.which("pandoc") is not None

    def supported_pairs(self) -> set[tuple[str, str]]:
        if not self.is_available():
            return set()
        formats = set(_PANDOC_FORMAT_MAP.keys())
        return {(src, dst) for src in formats for dst in formats if src != dst}

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        if not self.is_available():
            raise ConversionError("Pandoc is disabled or not installed on this host.")

        src_ext = input_path.suffix.lower().lstrip(".")
        dst_ext = output_path.suffix.lower().lstrip(".")
        src_fmt = _PANDOC_FORMAT_MAP.get(src_ext)
        dst_fmt = _PANDOC_FORMAT_MAP.get(dst_ext)
        if not src_fmt or not dst_fmt:
            raise ConversionError(f"Unsupported Pandoc conversion: {src_ext} -> {dst_ext}")

        return await asyncio.to_thread(
            self._convert_sync, input_path, output_path, src_fmt, dst_fmt
        )

    def _convert_sync(
        self,
        input_path: Path,
        output_path: Path,
        src_fmt: str,
        dst_fmt: str,
    ) -> ConversionResult:
        import pypandoc

        try:
            pypandoc.convert_file(
                str(input_path),
                dst_fmt,
                format=src_fmt,
                outputfile=str(output_path),
                extra_args=["--standalone", "--sandbox"],
            )
        except Exception as exc:
            raise ConversionError(f"Pandoc conversion failed: {exc}") from exc

        if not output_path.exists():
            raise ConversionError("Pandoc finished without producing an output file.")
        return ConversionResult(output_path=output_path)
