"""Step 1 tests for subprocess process isolation, OOM detection, and timeout killing."""

import asyncio
from pathlib import Path
from unittest.mock import AsyncMock, patch

import pytest
from PIL import Image

from app.converters.base import ConversionError
from app.workers.subprocess_runner import run_conversion_in_subprocess


@pytest.mark.anyio
async def test_real_subprocess_conversion_png_to_jpg(tmp_path: Path) -> None:
    """Conversions execute in a fresh python -m app.workers.convert_worker subprocess."""
    src = tmp_path / "in.png"
    out = tmp_path / "out.jpg"
    Image.new("RGB", (24, 24), (10, 120, 220)).save(src)

    result = await run_conversion_in_subprocess(
        input_path=src,
        output_path=out,
        source_format="png",
        target_format="jpg",
        options={"quality": 80},
        timeout_seconds=30,
        memory_limit_mb=350,
    )

    assert result.output_path == out
    assert out.exists() and out.stat().st_size > 0


@pytest.mark.anyio
async def test_subprocess_detects_oom_exit_code(tmp_path: Path) -> None:
    """Exit code 137 / -9 / -6 is surfaced as a friendly out-of-memory ConversionError."""
    src = tmp_path / "in.png"
    out = tmp_path / "out.jpg"
    src.write_bytes(b"fake")

    class OomProc:
        returncode = 137

        async def communicate(self) -> tuple[bytes, bytes]:
            return b"", b"Killed"

    with patch("asyncio.create_subprocess_exec", return_value=OomProc()):
        with pytest.raises(ConversionError, match="ran out of memory"):
            await run_conversion_in_subprocess(
                input_path=src,
                output_path=out,
                source_format="png",
                target_format="jpg",
                memory_limit_mb=350,
            )


@pytest.mark.anyio
async def test_subprocess_timeout_kills_process_group(tmp_path: Path) -> None:
    """Wall-clock timeout kills the worker process group and returns a friendly error."""
    src = tmp_path / "in.png"
    out = tmp_path / "out.jpg"
    src.write_bytes(b"fake")

    class SlowProc:
        pid = 99999
        returncode = None

        def __init__(self) -> None:
            self.wait = AsyncMock(return_value=-9)

        async def communicate(self) -> tuple[bytes, bytes]:
            await asyncio.sleep(5.0)
            return b"", b""

        def kill(self) -> None:
            self.returncode = -9

    proc = SlowProc()

    with (
        patch("asyncio.create_subprocess_exec", return_value=proc),
        patch(
            "app.workers.subprocess_runner.kill_process_group",
            new=AsyncMock(),
        ) as mock_killpg,
    ):
        with pytest.raises(ConversionError, match="timed out"):
            await run_conversion_in_subprocess(
                input_path=src,
                output_path=out,
                source_format="png",
                target_format="jpg",
                timeout_seconds=0.05,  # type: ignore[arg-type]
            )

    mock_killpg.assert_awaited_once_with(proc)
