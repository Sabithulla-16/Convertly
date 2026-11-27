"""Steps 5, 6, and 7 tests: LibreOffice cleanup, disk safety, retries, and kill-switches."""

from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import httpx
import pytest
from fastapi import HTTPException

from app.converters.base import ConversionError
from app.converters.office import cleanup_leftover_soffice_processes
from app.converters.pdf_tools import PdfToolkitConverter
from app.converters.registry import build_default_registry
from app.core.config import Settings
from app.core.limits import check_disk_space
from app.core.resilience import retry_async
from app.utils.temp_files import sweep_stale_temp_dirs


def test_cleanup_leftover_soffice_processes_kills_only_soffice() -> None:
    """Startup cleanup kills orphaned soffice.bin/oosplash but leaves other processes."""
    soffice_proc = MagicMock()
    soffice_proc.info = {"pid": 101, "name": "soffice.bin"}
    other_proc = MagicMock()
    other_proc.info = {"pid": 102, "name": "python"}

    with patch(
        "app.converters.office.psutil.process_iter",
        return_value=[soffice_proc, other_proc],
    ):
        killed = cleanup_leftover_soffice_processes()

    assert killed == 1
    soffice_proc.kill.assert_called_once()
    other_proc.kill.assert_not_called()


def test_sweep_stale_temp_dirs_and_disk_check(tmp_path: Path) -> None:
    """Startup /tmp sweep removes valtry_*/lo_profile_* dirs; low disk returns 503."""
    stale_1 = tmp_path / "valtry_abc_123"
    stale_2 = tmp_path / "lo_profile_xyz"
    keep_dir = tmp_path / "unrelated_dir"
    stale_1.mkdir()
    stale_2.mkdir()
    keep_dir.mkdir()

    removed = sweep_stale_temp_dirs(tmp_path)
    assert removed == 2
    assert not stale_1.exists()
    assert not stale_2.exists()
    assert keep_dir.exists()

    settings = Settings(_env_file=None, min_free_disk_mb=200, admission_retry_after_seconds=30)
    low_disk = SimpleNamespace(total=10**9, used=9 * 10**8, free=50 * 1024 * 1024)
    with patch("app.core.limits.shutil.disk_usage", return_value=low_disk):
        with pytest.raises(HTTPException) as exc:
            check_disk_space(settings, tmp_path)

    assert exc.value.status_code == 503
    assert exc.value.headers == {"Retry-After": "30"}


@pytest.mark.anyio
async def test_retry_async_retries_transient_http_timeout() -> None:
    """retry_async retries transient httpx.TimeoutException and returns on success."""
    calls = 0

    async def flaky() -> str:
        nonlocal calls
        calls += 1
        if calls < 3:
            raise httpx.ReadTimeout("timed out")
        return "ok"

    result = await retry_async(flaky, attempts=3, base_delay=0.01, max_delay=0.02)
    assert result == "ok"
    assert calls == 3


@pytest.mark.anyio
async def test_kill_switch_flags_disable_pdf2docx_and_converters(tmp_path: Path) -> None:
    """Kill-switch env flags cleanly disable individual converters and PDF2DOCX."""
    pdf_conv = PdfToolkitConverter(enable_agpl=True, enable_pdf2docx=False)
    assert ("pdf", "docx") not in pdf_conv.supported_pairs()
    assert ("pdf", "png") in pdf_conv.supported_pairs()
    with pytest.raises(ConversionError, match="ENABLE_PDF2DOCX=false"):
        await pdf_conv.convert(tmp_path / "a.pdf", tmp_path / "a.docx")

    settings = Settings(
        _env_file=None,
        enable_image_converter=False,
        enable_data_converter=False,
    )
    registry = build_default_registry(settings)
    assert registry.get_converter("png", "jpg") is None
    assert registry.get_converter("csv", "json") is None
