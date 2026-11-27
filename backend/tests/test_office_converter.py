"""Phase 6 tests for OfficeConverter (LibreOffice wrapper and PPTX -> DOCX)."""

import asyncio
from pathlib import Path
from unittest.mock import AsyncMock, patch

import pytest
from docx import Document as DocxDocument
from pptx import Presentation

from app.converters.base import ConversionError
from app.converters.office import OfficeConverter


def _create_sample_pptx(path: Path) -> Path:
    prs = Presentation()
    slide = prs.slides.add_slide(prs.slide_layouts[1])
    slide.shapes.title.text = "Quarterly Review"
    slide.placeholders[1].text = "Revenue grew 25%."
    prs.save(str(path))
    return path


def test_feature_flag_disables_libreoffice_pairs() -> None:
    """When enable_libreoffice=False, only pptx -> docx is exposed."""
    conv = OfficeConverter(enable_libreoffice=False)
    assert conv.supported_pairs() == {("pptx", "docx")}
    assert conv.resolve_soffice_binary() is None


@pytest.mark.anyio
async def test_pptx_to_docx_extracts_text_with_best_effort_warning(tmp_path: Path) -> None:
    """PPTX -> DOCX extracts slide text and returns a best-effort warning."""
    src = _create_sample_pptx(tmp_path / "deck.pptx")
    out = tmp_path / "deck.docx"

    conv = OfficeConverter(enable_libreoffice=False)
    result = await conv.convert(src, out)

    assert out.exists()
    assert any("best-effort" in w for w in result.warnings)
    doc = DocxDocument(str(out))
    full_text = "\n".join(p.text for p in doc.paragraphs)
    assert "Quarterly Review" in full_text
    assert "Revenue grew 25%." in full_text


@pytest.mark.anyio
async def test_libreoffice_subprocess_uses_isolated_profile_and_cleans_up(
    tmp_path: Path,
) -> None:
    """LibreOffice invocation passes -env:UserInstallation and removes its profile dir."""
    src = tmp_path / "doc.docx"
    src.write_bytes(b"PK\x03\x04dummy")
    out = tmp_path / "doc.pdf"
    captured_args: list[str] = []

    class FakeProc:
        returncode = 0

        async def communicate(self) -> tuple[bytes, bytes]:
            (tmp_path / "doc.pdf").write_bytes(b"%PDF-1.4\n")
            return b"ok", b""

    async def fake_exec(*args: str, **kwargs: object) -> FakeProc:
        captured_args.extend(args)
        return FakeProc()

    conv = OfficeConverter(enable_libreoffice=True, libreoffice_path="/usr/bin/soffice")
    with (
        patch.object(OfficeConverter, "resolve_soffice_binary", return_value="/usr/bin/soffice"),
        patch("asyncio.create_subprocess_exec", side_effect=fake_exec),
    ):
        res = await conv.convert(src, out)

    assert res.output_path == out
    assert out.exists()
    profile_flags = [a for a in captured_args if a.startswith("-env:UserInstallation=")]
    assert len(profile_flags) == 1
    profile_uri = profile_flags[0].split("=", 1)[1]
    assert profile_uri.startswith("file:///")
    # Ensure temporary profile directory was cleaned up
    profile_path = Path(profile_uri.replace("file:///", "").replace("file://", ""))
    assert not profile_path.exists()


@pytest.mark.anyio
async def test_libreoffice_timeout_kills_process_and_raises(tmp_path: Path) -> None:
    """LibreOffice timeout kills the subprocess and raises ConversionError."""
    src = tmp_path / "slow.docx"
    src.write_bytes(b"PK\x03\x04dummy")
    out = tmp_path / "slow.pdf"

    class HangingProc:
        returncode: int | None = None

        def __init__(self) -> None:
            self.kill_called = False
            self.wait = AsyncMock(return_value=-9)

        async def communicate(self) -> tuple[bytes, bytes]:
            await asyncio.sleep(5.0)
            return b"", b""

        def kill(self) -> None:
            self.kill_called = True
            self.returncode = -9

    proc = HangingProc()

    async def fake_exec(*args: str, **kwargs: object) -> HangingProc:
        return proc

    conv = OfficeConverter(
        enable_libreoffice=True,
        libreoffice_path="/usr/bin/soffice",
        timeout_seconds=0.05,  # type: ignore[arg-type]
    )
    with (
        patch.object(OfficeConverter, "resolve_soffice_binary", return_value="/usr/bin/soffice"),
        patch("asyncio.create_subprocess_exec", side_effect=fake_exec),
    ):
        with pytest.raises(ConversionError, match="timed out"):
            await conv.convert(src, out)

    assert proc.kill_called is True
    proc.wait.assert_awaited_once()
