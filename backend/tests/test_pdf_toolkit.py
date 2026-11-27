"""Phase 5 tests for PdfToolkitConverter (permissive and AGPL paths)."""

import zipfile
from pathlib import Path

import fitz
import pikepdf
import pytest

from app.converters.base import ConversionError
from app.converters.pdf_tools import PdfToolkitConverter, parse_page_ranges


def _make_pdf(path: Path, texts: list[str]) -> Path:
    """Create a multi-page PDF with text on each page using PyMuPDF."""
    doc = fitz.open()
    for text in texts:
        page = doc.new_page(width=200, height=200)
        page.insert_text((20, 50), text)
    doc.save(path)
    doc.close()
    return path


def test_parse_page_ranges() -> None:
    """Page range parser handles single pages, ranges, and rejects invalid input."""
    assert parse_page_ranges("1-3, 5", 5) == [0, 1, 2, 4]
    with pytest.raises(ConversionError):
        parse_page_ranges("0-2", 5)
    with pytest.raises(ConversionError):
        parse_page_ranges("4-6", 5)


@pytest.mark.anyio
async def test_pdf_merge_extract_rotate_and_split(tmp_path: Path) -> None:
    """Merge, extract, rotate, and split work in permissive mode."""
    p1 = _make_pdf(tmp_path / "p1.pdf", ["Page 1"])
    p2 = _make_pdf(tmp_path / "p2.pdf", ["Page 2", "Page 3"])
    merged = tmp_path / "merged.pdf"
    extracted = tmp_path / "extracted.pdf"
    rotated = tmp_path / "rotated.pdf"
    split_zip = tmp_path / "split.zip"

    conv = PdfToolkitConverter(enable_agpl=False)

    await conv.convert(p1, merged, {"action": "merge", "extra_input_paths": [p2]})
    with pikepdf.open(merged) as pdf:
        assert len(pdf.pages) == 3

    await conv.convert(merged, extracted, {"action": "extract", "pages": "1,3"})
    with pikepdf.open(extracted) as pdf:
        assert len(pdf.pages) == 2

    await conv.convert(p1, rotated, {"action": "rotate", "angle": 90})
    with pikepdf.open(rotated) as pdf:
        assert int(pdf.pages[0].get("/Rotate", 0)) == 90

    await conv.convert(merged, split_zip, {"action": "split", "ranges": ["1-2", "3"]})
    with zipfile.ZipFile(split_zip, "r") as zf:
        assert sorted(zf.namelist()) == ["part_1.pdf", "part_2.pdf"]


@pytest.mark.anyio
async def test_pdf_protect_unlock_and_compress(tmp_path: Path) -> None:
    """Protect, unlock, and permissive pikepdf compress work cleanly."""
    src = _make_pdf(tmp_path / "doc.pdf", ["Secret text"])
    locked = tmp_path / "locked.pdf"
    unlocked = tmp_path / "unlocked.pdf"
    compressed = tmp_path / "compressed.pdf"

    conv = PdfToolkitConverter(enable_agpl=False)
    await conv.convert(src, locked, {"action": "protect", "password": "pw123"})

    with pytest.raises(pikepdf.PasswordError):
        pikepdf.open(locked)

    with pytest.raises(ConversionError, match="Incorrect PDF password"):
        await conv.convert(locked, unlocked, {"action": "unlock", "password": "wrong"})

    await conv.convert(locked, unlocked, {"action": "unlock", "password": "pw123"})
    with pikepdf.open(unlocked) as pdf:
        assert len(pdf.pages) == 1

    await conv.convert(src, compressed, {"action": "compress"})
    assert compressed.exists()


@pytest.mark.anyio
async def test_pdf_to_txt_permissive_and_agpl_gating(tmp_path: Path) -> None:
    """Permissive mode extracts text via pypdf and blocks AGPL-only image/DOCX exports."""
    src = _make_pdf(tmp_path / "text.pdf", ["Hello Permissive"])
    txt_out = tmp_path / "out.txt"

    permissive = PdfToolkitConverter(enable_agpl=False)
    await permissive.convert(src, txt_out)
    assert "Hello Permissive" in txt_out.read_text(encoding="utf-8")

    with pytest.raises(ConversionError, match="ENABLE_AGPL_PDF_TOOLS"):
        await permissive.convert(src, tmp_path / "out.png")


@pytest.mark.anyio
async def test_pdf_to_images_and_docx_agpl_mode(tmp_path: Path) -> None:
    """AGPL mode renders PDF to PNG and converts PDF to DOCX with best-effort warning."""
    src = _make_pdf(tmp_path / "sample.pdf", ["Hello AGPL"])
    png_out = tmp_path / "page.png"
    docx_out = tmp_path / "out.docx"

    agpl = PdfToolkitConverter(enable_agpl=True)
    await agpl.convert(src, png_out)
    assert png_out.exists() and png_out.stat().st_size > 0

    res = await agpl.convert(src, docx_out)
    assert docx_out.exists() and docx_out.stat().st_size > 0
    assert any("best-effort" in w for w in res.warnings)
